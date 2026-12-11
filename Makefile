.PHONY: floci-up floci-wait floci-down fmt validate-all test lock-providers init-local plan-local apply-local verify-local verify-drift-local destroy-local db-tunnel clean

TF_LOCAL_DIR        := environments/local-floci
DB_PASS             ?= LocalDevPass123!
LOCAL_DB_PORT       ?= 5432
TF_PLUGIN_CACHE_DIR ?= /tmp/tf-plugin-cache
export TF_PLUGIN_CACHE_DIR

floci-up:
	docker compose -f docker-compose.floci.yml up -d
	@$(MAKE) floci-wait

floci-wait:
	@echo "Waiting for Floci on http://localhost:4566 ..."
	@for i in $$(seq 1 30); do \
		code="$$(curl -s -o /dev/null -w '%{http_code}' http://localhost:4566/ || echo 000)"; \
		case "$$code" in \
			[234]*) echo "Floci is reachable on :4566 (HTTP $$code)"; exit 0 ;; \
		esac; \
		sleep 1; \
	done; \
	echo "Floci did not become ready in time" >&2; exit 1

floci-down:
	docker compose -f docker-compose.floci.yml down -v

fmt:
	terraform fmt -recursive

validate-all:
	@mkdir -p "$(TF_PLUGIN_CACHE_DIR)"
	terraform fmt -check -recursive
	@set -e; for dir in bootstrap environments/local-floci environments/staging environments/prod; do \
		echo "=== Validating $$dir ==="; \
		terraform -chdir=$$dir init -backend=false -input=false >/dev/null && \
		terraform -chdir=$$dir validate; \
	done

test:
	@mkdir -p "$(TF_PLUGIN_CACHE_DIR)"
	@set -e; for dir in bootstrap modules/* environments/prod environments/staging; do \
		echo "=== Testing $$dir ==="; \
		terraform -chdir=$$dir init -backend=false -input=false >/dev/null && \
		terraform -chdir=$$dir test; \
	done

lock-providers:
	@set -e; for dir in bootstrap environments/local-floci environments/staging environments/prod; do \
		echo "=== Locking providers in $$dir ==="; \
		terraform -chdir=$$dir providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=darwin_amd64; \
	done

init-local:
	terraform -chdir=$(TF_LOCAL_DIR) init -input=false

plan-local: init-local
	TF_VAR_db_password="$(DB_PASS)" terraform -chdir=$(TF_LOCAL_DIR) plan -input=false

apply-local: init-local
	TF_VAR_db_password="$(DB_PASS)" terraform -chdir=$(TF_LOCAL_DIR) apply -auto-approve -input=false

verify-local:
	python3 scripts/verify-local.py

verify-drift-local:
	@set -e; trap 'rm -f $(TF_LOCAL_DIR)/replan.bin' EXIT; \
		TF_VAR_db_password="$(DB_PASS)" terraform -chdir=$(TF_LOCAL_DIR) plan -out=replan.bin -input=false >/dev/null; \
		terraform -chdir=$(TF_LOCAL_DIR) show -json replan.bin | python3 scripts/verify-local.py --check-plan

destroy-local:
	TF_VAR_db_password="$(DB_PASS)" terraform -chdir=$(TF_LOCAL_DIR) destroy -auto-approve -input=false

db-tunnel:
	@set -e; \
		instance_id="$$(terraform -chdir=environments/staging output -raw app_instance_id)"; \
		db_host="$$(terraform -chdir=environments/staging output -raw db_address)"; \
		echo "Forwarding localhost:$(LOCAL_DB_PORT) -> $$db_host:5432 via SSM target $$instance_id"; \
		aws ssm start-session --target "$$instance_id" \
			--document-name AWS-StartPortForwardingSessionToRemoteHost \
			--parameters "{\"host\":[\"$$db_host\"],\"portNumber\":[\"5432\"],\"localPortNumber\":[\"$(LOCAL_DB_PORT)\"]}"

clean:
	rm -rf $(TF_LOCAL_DIR)/.terraform $(TF_LOCAL_DIR)/*.tfstate*
