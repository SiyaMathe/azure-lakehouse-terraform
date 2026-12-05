TF  ?= terraform
ENV ?= dev

.PHONY: check fmt init validate test lint scan plan apply destroy

check: fmt validate test lint scan  ## everything CI runs - no Azure credentials needed

fmt:
	$(TF) fmt -check -recursive -diff

init:
	$(TF) init -backend=false -input=false

validate: init
	$(TF) validate

test: init
	$(TF) test

lint:
	tflint --init && tflint --recursive --format compact

scan:
	checkov -d . --framework terraform --compact --quiet

# --- real deployments (needs `az login` and a state storage account) -------------------
plan:
	$(TF) init -reconfigure -backend-config=environments/$(ENV).backend.hcl
	$(TF) plan -var-file=environments/$(ENV).tfvars -out=$(ENV).tfplan

apply:
	$(TF) apply $(ENV).tfplan

destroy:
	$(TF) destroy -var-file=environments/$(ENV).tfvars
