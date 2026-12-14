variable "project" {
  description = "Your GCP project ID"
  type        = string
  default     = "de-zoomcamp-brendan-26"
}

variable "region" {
  description = "GCP region for resources"
  type        = string
  default     = "us-central1"
}

variable "bq_dataset" {
  description = "BigQuery dataset ID"
  type        = string
  default     = "flight_delays"
}
