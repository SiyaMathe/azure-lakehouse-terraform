config {
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "all"
}

plugin "azurerm" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}

# Modules are consumed from this repo only, so a pinned source ref is not applicable.
rule "terraform_module_pinned_source" {
  enabled = false
}
