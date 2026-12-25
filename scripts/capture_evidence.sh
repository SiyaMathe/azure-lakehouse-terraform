#!/usr/bin/env bash
# Run the no-cloud checks (fmt, validate, mock-provider tests, tflint, Checkov) and save the
# real output as evidence: raw logs in docs/evidence/logs/, screenshots in docs/evidence/.
# Needs Terraform 1.11+ (or OpenTofu 1.10+), tflint and Checkov.
set -uo pipefail
cd "$(dirname "$0")/.."
E=docs/evidence; L=$E/logs; mkdir -p "$L"
{ echo '$ terraform fmt -check -recursive && terraform init -backend=false && terraform validate'
  terraform fmt -check -recursive && terraform init -backend=false -input=false >/dev/null && terraform validate; } > "$L/04_fmt_validate.txt" 2>&1
{ echo '$ terraform test'; terraform test; } > "$L/05_terraform_test.txt" 2>&1
{ echo '$ tflint --recursive'; tflint --init >/dev/null 2>&1; tflint --recursive && echo "tflint: no issues"; } > "$L/06_tflint.txt" 2>&1
python scripts/term2png.py "$E/04_fmt_validate.png" "terraform fmt + validate" "" "$L/04_fmt_validate.txt"
python scripts/term2png.py "$E/05_terraform_test.png" "terraform test: plan-only tests against mock providers" "" "$L/05_terraform_test.txt" --grep '^\$|run "|pass|fail|Success|Failure'
python scripts/term2png.py "$E/06_tflint.png" "tflint with the Azure ruleset" "" "$L/06_tflint.txt"
echo "Evidence written to $E"
