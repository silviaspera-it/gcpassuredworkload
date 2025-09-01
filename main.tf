# Google Cloud provider configuration
provider "google" {
  # Ensure your credentials are configured
  # Example: run 'gcloud auth application-default login' before starting terraform
}

# ---------------------------------------------------------------------------------
# 1. CREATION OF THE EU DATA BOUNDARY FOLDER
#    This resource creates a folder managed by Assured Workloads.
#    Policy constraints are applied by GCP in the background as part
#    of the "REGIONAL_CONTROLS" compliance regime.
# ---------------------------------------------------------------------------------
resource "google_assured_workloads_workload" "eu_data_boundary_folder" {
  provider = google

  display_name      = "EU Data Boundary Folder"
  location          = "europe-west1" # Workload control region
  organization      = "organizations/51943645034" # REPLACE with your Organization ID
  billing_account   = "billingAccounts/010B89-27BF16-3B4E79" # REPLACE with your Billing Account

  compliance_regime = "REGIONAL_CONTROLS"

  resource_settings {
    resource_type = "CONSUMER_FOLDER"
  }

  labels = {
    "environment" = "production-eu"
    "purpose"    = "sensitive-eu-data"
  }
}

# Output the folder ID for reference
output "eu_folder_id" {
  description = "The ID of the folder created with EU Data Boundary constraints."
  value       = google_assured_workloads_workload.eu_data_boundary_folder.resource_settings[0].resource_id
}


# ---------------------------------------------------------------------------------
# 2. CREATION OF A TEST PROJECT INSIDE THE FOLDER
#    This project will automatically inherit the EU Data Boundary constraints.
# ---------------------------------------------------------------------------------
resource "google_project" "test_project_in_eu_folder" {
  provider = google

  name       = "eu-boundary-test-project"
  project_id = "eu-boundary-test-project-12345" # REPLACE with a unique ID
  folder_id  = google_assured_workloads_workload.eu_data_boundary_folder.resource_settings[0].resource_id
  billing_account = google_assured_workloads_workload.eu_data_boundary_folder.billing_account

  # Explicitly depends on the workload creation to ensure correct order
  depends_on = [google_assured_workloads_workload.eu_data_boundary_folder]
}

# Necessary to give GCP time to propagate policies and enable APIs
resource "time_sleep" "wait_for_project_setup" {
  create_duration = "60s"
  depends_on = [google_project.test_project_in_eu_folder]
}


# ---------------------------------------------------------------------------------
# 3. VIOLATION TEST: ATTEMPT TO CREATE A NON-COMPLIANT RESOURCE
#    This resource is designed to FAIL.
#    Its failure demonstrates that the gcp.resourceLocations constraint
#    is active and working.
# ---------------------------------------------------------------------------------
resource "google_storage_bucket" "violating_bucket" {
  provider = google

  name          = "bucket-violating-eu-boundary-12345" # REPLACE with a unique name
  project       = google_project.test_project_in_eu_folder.project_id
  location      = "US-CENTRAL1" # <-- VIOLATION! Attempting to create a resource outside the EU.

  uniform_bucket_level_access = true

  # Depends on the project and the wait time
  depends_on = [time_sleep.wait_for_project_setup]
}