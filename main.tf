# This block fetches the project details (like the project number) 
# for the Hub project using the ID provided in your variables.
data "google_project" "hub" {
  project_id = var.hub_project_id
}

# 1. The Central Dataplex Lake
resource "google_dataplex_lake" "kc_lake" {
  name         = "kc-governance-lake"
  project      = var.hub_project_id
  location     = var.region
  display_name = "Knowledge Catalog POC Lake"
}

# 2. The Dataplex Zone (Updated with discovery_spec)
resource "google_dataplex_zone" "kc_zone" {
  name         = "kc-governance-zone"
  project      = var.hub_project_id
  location     = var.region
  lake         = google_dataplex_lake.kc_lake.name
  type         = "RAW"
  
  resource_spec { 
    location_type = "SINGLE_REGION" 
  }

  discovery_spec {
    enabled = false # We are using our own engine, so we keep auto-discovery off for now
  }
}

# 3. Create 3 BigQuery Datasets (One for each environment)
resource "google_bigquery_dataset" "env_datasets" {
  for_each   = toset(var.environments)
  project    = var.spoke_project_id
  dataset_id = "tpc_h_prod_iac_${each.key}"
  location   = var.region
}

# 4. Create 3 Scoped Aspect Types (One for each environment)
resource "google_dataplex_aspect_type" "scoped_business_rules" {
  for_each       = toset(var.environments)
  project        = var.hub_project_id
  location       = var.region
  aspect_type_id = "business-rule-v1-${each.key}"

  metadata_template = jsonencode({
    name = "business_rule_${each.key}"
    type = "record"
    recordFields = [
      { name = "sql_formula", type = "string", index = 1 },
      { name = "status", type = "string", index = 2 }
    ]
  })
}

# 5. Create 3 Dataplex Assets (Updated with discovery_spec)
resource "google_dataplex_asset" "env_assets" {
  for_each      = toset(var.environments)
  name          = "asset-${each.key}-tpc-h"
  project       = var.hub_project_id
  location      = var.region
  lake          = google_dataplex_lake.kc_lake.name
  dataplex_zone = google_dataplex_zone.kc_zone.name
  
  resource_spec {
    name = "projects/${var.spoke_project_id}/datasets/${google_bigquery_dataset.env_datasets[each.key].dataset_id}"
    type = "BIGQUERY_DATASET"
  }

  discovery_spec {
    enabled = false # Keeps the asset from being automatically scanned
  }
}

# 6. IAM Handshake: Grant Dataplex Service Agent access to the 3 datasets
resource "google_bigquery_dataset_iam_member" "dataplex_handshake" {
  for_each   = toset(var.environments)
  project    = var.spoke_project_id
  dataset_id = google_bigquery_dataset.env_datasets[each.key].dataset_id
  role       = "roles/bigquery.metadataViewer"
  
  # Construction: service-{PROJECT_NUMBER}@gcp-sa-dataplex.iam.gserviceaccount.com
  member     = "serviceAccount:service-${data.google_project.hub.number}@gcp-sa-dataplex.iam.gserviceaccount.com"
}