# Copyright 2024 Google LLC
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      https://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Create a Google Service Account for Dataflow service to fulfill the log export to Datadog.
resource "google_service_account" "dataflow_datadog_export_sa" {
  account_id   = "dataflow-datadog-export-sa"
  display_name = "Dataflow Service Account"
  description  = "Service account used by the Dataflow service to export logs to Datadog."
  project      = var.project_id
}

# The worker SA only runs the job; Terraform creates it. roles/dataflow.worker is
# the one project-level role it needs. Everything else is granted on the specific
# resource the pipeline touches.
resource "google_project_iam_member" "dataflow_datadog_sa_roles" {
  project = var.project_id
  for_each = toset([
    "roles/dataflow.worker",
  ])
  role   = each.key
  member = "serviceAccount:${google_service_account.dataflow_datadog_export_sa.email}"
}

locals {
  dataflow_datadog_sa_member = "serviceAccount:${google_service_account.dataflow_datadog_export_sa.email}"
}

# Consume log messages from the input subscription.
resource "google_pubsub_subscription_iam_member" "dataflow_datadog_sa_subscriber" {
  project      = var.project_id
  subscription = google_pubsub_subscription.datadog_topic_sub.name
  role         = "roles/pubsub.subscriber"
  member       = local.dataflow_datadog_sa_member
}

# Dataflow reads topic and subscription config (ack deadline, unsupported settings).
resource "google_pubsub_subscription_iam_member" "dataflow_datadog_sa_subscription_viewer" {
  project      = var.project_id
  subscription = google_pubsub_subscription.datadog_topic_sub.name
  role         = "roles/pubsub.viewer"
  member       = local.dataflow_datadog_sa_member
}

resource "google_pubsub_topic_iam_member" "dataflow_datadog_sa_topic_viewer" {
  for_each = {
    input       = google_pubsub_topic.datadog_topic.id
    dead_letter = google_pubsub_topic.output_dead_letter.id
  }
  project = var.project_id
  topic   = each.value
  role    = "roles/pubsub.viewer"
  member  = local.dataflow_datadog_sa_member
}

# Publish messages that Datadog rejects.
resource "google_pubsub_topic_iam_member" "dataflow_datadog_sa_dead_letter_publisher" {
  project = var.project_id
  topic   = google_pubsub_topic.output_dead_letter.id
  role    = "roles/pubsub.publisher"
  member  = local.dataflow_datadog_sa_member
}

# Read the Datadog API key.
resource "google_secret_manager_secret_iam_member" "dataflow_datadog_sa_secret_accessor" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.datadog_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = local.dataflow_datadog_sa_member
}

# Read and write the job's temp and staging files.
resource "google_storage_bucket_iam_member" "dataflow_datadog_sa_temp_bucket" {
  bucket = google_storage_bucket.temp_files_bucket.name
  role   = "roles/storage.objectAdmin"
  member = local.dataflow_datadog_sa_member
}
