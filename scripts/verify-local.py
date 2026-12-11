#!/usr/bin/env python3
"""Verify local Floci AWS resources and Terraform zero-drift plan idempotency."""

import argparse
import json
import os
import subprocess
import sys

ENDPOINT = os.environ.get("FLOCI_ENDPOINT", "http://localhost:4566")
REGION = os.environ.get("AWS_REGION", "us-east-1")
NAME_PREFIX = os.environ.get("NAME_PREFIX", "aws-prod-infra-local-floci")
EXPECTED_VPC_CIDR = os.environ.get("EXPECTED_VPC_CIDR", "10.10.0.0/16")

AWS_ENV = {
    **os.environ,
    "AWS_ACCESS_KEY_ID": "test",
    "AWS_SECRET_ACCESS_KEY": "test",
    "AWS_DEFAULT_REGION": REGION,
    "AWS_PAGER": "",
}


def aws_json(*args: str) -> dict:
    """Invoke AWS CLI against the local Floci endpoint and parse JSON output."""
    cmd = ["aws", "--endpoint-url", ENDPOINT, "--region", REGION, *args, "--output", "json"]
    res = subprocess.run(cmd, env=AWS_ENV, capture_output=True, text=True, check=True)
    return json.loads(res.stdout)


def check_plan() -> None:
    """Verify Terraform replan JSON contains no unexpected resource changes."""
    plan = json.load(sys.stdin)
    unexpected = []
    for rc in plan.get("resource_changes", []):
        actions = rc["change"]["actions"]
        if actions == ["no-op"]:
            continue
        before = rc["change"].get("before") or {}
        after = rc["change"].get("after") or {}
        diffs = {
            k: (before.get(k), after.get(k))
            for k in set(before) | set(after)
            if before.get(k) != after.get(k)
        }
        # Known Floci 2.5.0 quirk: returns "000000000000/sg-..." on same-account SG references.
        if (
            actions == ["update"]
            and rc["type"] == "aws_vpc_security_group_ingress_rule"
            and list(diffs.keys()) == ["referenced_security_group_id"]
        ):
            prev_sg, next_sg = diffs["referenced_security_group_id"]
            if prev_sg == f"000000000000/{next_sg}":
                continue
        unexpected.append((rc["address"], actions, diffs))
    assert not unexpected, f"Unexpected Terraform plan drift: {unexpected}"
    print("Zero-drift idempotency verified across all provisioned resources")


def verify_resources() -> None:
    """Run all 10 AWS CLI resource & security assertions against Floci."""
    print("=== 1. Verifying VPC ===")
    vpcs = aws_json("ec2", "describe-vpcs", "--filters", f"Name=tag:Name,Values={NAME_PREFIX}-vpc").get("Vpcs", [])
    assert vpcs, "VPC not found"
    cidr = vpcs[0]["CidrBlock"]
    assert cidr == EXPECTED_VPC_CIDR, f"Unexpected CIDR: {cidr}"
    vpc_id = vpcs[0]["VpcId"]
    print(f"VPC: {vpc_id} ({EXPECTED_VPC_CIDR})")

    print("=== 2. Verifying Multi-AZ Subnets (>= 4 subnets across >= 2 AZs) ===")
    subnets = aws_json("ec2", "describe-subnets", "--filters", f"Name=vpc-id,Values={vpc_id}").get("Subnets", [])
    azs = sorted({s["AvailabilityZone"] for s in subnets})
    assert len(subnets) >= 4, f"Expected >= 4 subnets, got {len(subnets)}"
    assert len(azs) >= 2, f"Expected >= 2 AZs, got {azs}"
    print(f"Verified {len(subnets)} subnets across AZs: {azs}")

    print("=== 3. Verifying Security Groups & Least-Privilege Rules (app-sg & db-sg) ===")
    sgs = aws_json(
        "ec2",
        "describe-security-groups",
        "--filters",
        f"Name=vpc-id,Values={vpc_id}",
        f"Name=tag:Name,Values={NAME_PREFIX}-app-sg,{NAME_PREFIX}-db-sg",
    ).get("SecurityGroups", [])
    assert len(sgs) == 2, f"Expected 2 SGs, got {len(sgs)}"
    by_tag = {
        next((t["Value"] for t in sg.get("Tags", []) if t["Key"] == "Name"), None): sg
        for sg in sgs
    }
    app_sg, db_sg = by_tag[f"{NAME_PREFIX}-app-sg"], by_tag[f"{NAME_PREFIX}-db-sg"]
    app_id, db_id = app_sg["GroupId"], db_sg["GroupId"]

    app_ports = set()
    for perm in app_sg.get("IpPermissions", []):
        fp, tp = perm.get("FromPort"), perm.get("ToPort")
        if fp is not None and tp is not None:
            assert not (fp <= 22 <= tp), f"app-sg must not expose SSH port 22: {perm}"
            assert not (fp <= 443 <= tp), f"app-sg must not expose unused HTTPS port 443: {perm}"
            app_ports.update(range(fp, tp + 1))
    assert app_ports == {80}, f"Expected app-sg port 80 only, got {sorted(app_ports)}"

    has_5432_from_app = False
    for perm in db_sg.get("IpPermissions", []):
        for r in perm.get("IpRanges", []):
            assert r.get("CidrIp") != "0.0.0.0/0", f"db-sg must not allow 0.0.0.0/0: {perm}"
        if perm.get("FromPort") == 5432 and perm.get("ToPort") == 5432:
            if app_id in [p.get("GroupId") for p in perm.get("UserIdGroupPairs", [])]:
                has_5432_from_app = True
    assert has_5432_from_app, "db-sg must allow TCP 5432 strictly from app-sg"
    print(f"Verified app-sg ({app_id}) [no SSH :22 or :443, allows :80 only] & db-sg ({db_id}) [:5432 from app-sg only]")

    print("=== 4. Verifying EC2 Instance & IMDSv2 ===")
    res = aws_json(
        "ec2",
        "describe-instances",
        "--filters",
        f"Name=vpc-id,Values={vpc_id}",
        "Name=instance-state-name,Values=pending,running",
    ).get("Reservations", [])
    instances = [i for r in res for i in r.get("Instances", [])]
    assert instances, "EC2 instance not found"
    inst = instances[0]
    tokens = inst.get("MetadataOptions", {}).get("HttpTokens")
    if tokens:
        assert tokens == "required", f"Expected IMDSv2 HttpTokens=required, got {tokens}"
        print(f"EC2 Instance: {inst['InstanceId']} (IMDSv2 HttpTokens={tokens})")
    else:
        print(f"EC2 Instance: {inst['InstanceId']} (WARN: MetadataOptions omitted by emulator)")

    print("=== 5. Verifying RDS PostgreSQL Instance Security ===")
    dbs = aws_json("rds", "describe-db-instances", "--db-instance-identifier", f"{NAME_PREFIX}-postgres").get("DBInstances", [])
    assert dbs, "RDS instance not found"
    db = dbs[0]
    db_status = db.get("DBInstanceStatus")
    assert db_status, "RDS status empty"
    pub, enc = db.get("PubliclyAccessible"), db.get("StorageEncrypted")
    if pub is not None:
        assert pub is False, f"Expected PubliclyAccessible=False, got {pub}"
    if enc is not None:
        assert enc is True, f"Expected StorageEncrypted=True, got {enc}"
    print(f"RDS {db['DBInstanceIdentifier']}: status={db_status}, publicly_accessible={pub}, encrypted={enc}")

    print("=== 6. Verifying IAM Role & Attached App Policy ===")
    role = aws_json("iam", "get-role", "--role-name", f"{NAME_PREFIX}-ec2-role").get("Role", {})
    role_arn = role.get("Arn", "")
    assert role_arn and role_arn != "None", "IAM role not found"
    policies = [
        p["PolicyName"]
        for p in aws_json("iam", "list-attached-role-policies", "--role-name", f"{NAME_PREFIX}-ec2-role").get("AttachedPolicies", [])
    ]
    expected_policy = f"{NAME_PREFIX}-ec2-app-policy"
    assert expected_policy in policies, f"Expected attached policy {expected_policy}, got {policies}"
    print(f"IAM Role: {role_arn} (attached: {expected_policy})")

    print("=== 7. Verifying S3 App Bucket Hardening (PAB, AES256, Versioning, TLS Policy) ===")
    bucket_name = f"{NAME_PREFIX}-assets-local"
    buckets = {b["Name"] for b in aws_json("s3api", "list-buckets").get("Buckets", [])}
    assert bucket_name in buckets, f"S3 bucket {bucket_name} not found"
    pab = aws_json("s3api", "get-public-access-block", "--bucket", bucket_name).get("PublicAccessBlockConfiguration", {})
    for k in ("BlockPublicAcls", "IgnorePublicAcls", "BlockPublicPolicy", "RestrictPublicBuckets"):
        assert pab.get(k) is True, f"PublicAccessBlock {k} must be True, got {pab}"
    enc_rules = aws_json("s3api", "get-bucket-encryption", "--bucket", bucket_name).get("ServerSideEncryptionConfiguration", {}).get("Rules", [])
    algos = [r["ApplyServerSideEncryptionByDefault"]["SSEAlgorithm"] for r in enc_rules]
    assert "AES256" in algos, f"Expected AES256 encryption, got {algos}"
    ver = aws_json("s3api", "get-bucket-versioning", "--bucket", bucket_name).get("Status")
    assert ver == "Enabled", f"Expected Versioning Enabled, got {ver}"
    pol_raw = aws_json("s3api", "get-bucket-policy", "--bucket", bucket_name).get("Policy", "")
    assert "aws:SecureTransport" in pol_raw, "Expected TLS-only SecureTransport policy on bucket"
    print(f"S3 Bucket {bucket_name}: PAB=all-true, SSE=AES256, Versioning=Enabled, TLS-only=yes")

    print("=== 8. Verifying CloudWatch Log Group ===")
    expected_lg = f"/aws/ec2/{NAME_PREFIX}"
    log_groups = [
        lg["logGroupName"]
        for lg in aws_json("logs", "describe-log-groups", "--log-group-name-prefix", expected_lg).get("logGroups", [])
    ]
    assert expected_lg in log_groups, f"Log group {expected_lg} not found"
    print(f"Log Group: {expected_lg}")

    print("=== 9. Verifying CloudWatch Metric Alarms ===")
    expected_alarms = {f"{NAME_PREFIX}-ec2-high-cpu", f"{NAME_PREFIX}-ec2-status-check"}
    alarms = {
        a["AlarmName"]
        for a in aws_json("cloudwatch", "describe-alarms", "--alarm-names", *sorted(expected_alarms)).get("MetricAlarms", [])
    }
    missing = sorted(expected_alarms - alarms)
    assert not missing, f"Missing CloudWatch alarms: {missing}"
    print(f"CloudWatch Alarms verified: {sorted(alarms)}")

    print("=== 10. Verifying SNS Alerts Topic ===")
    topics = [t["TopicArn"] for t in aws_json("sns", "list-topics").get("Topics", [])]
    expected_suffix = f":{NAME_PREFIX}-alerts"
    matched = [t for t in topics if t.endswith(expected_suffix)]
    assert matched, f"Expected SNS topic ending with {expected_suffix}, got {topics}"
    print(f"SNS Topic verified: {matched[0]}")

    print("ALL LOCAL FLOCI RESOURCE CHECKS PASSED")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--check-plan",
        action="store_true",
        help="Read Terraform plan JSON from stdin and fail on unexpected drift.",
    )
    args = parser.parse_args()
    if args.check_plan:
        check_plan()
    else:
        verify_resources()


if __name__ == "__main__":
    main()
