terraform {
 required_version = ">= 1.12.0"

 required_providers {
 infoblox = {
 source = "infobloxopen/infoblox"
 version = ">= 2.5.0, < 3.0"
 }
 }
}

# NOTE: This module intentionally declares NO `provider "infoblox" {}` block.
# Grid connection details (INFOBLOX_SERVER / INFOBLOX_USERNAME / INFOBLOX_PASSWORD,
# plus SSLMODE / WAPI_VERSION) are configured at the root module / pipeline level
# via environment variables or a root provider block. Credentials are never passed
# as module variables or emitted as outputs.
