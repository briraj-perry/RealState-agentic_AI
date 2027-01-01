#!/usr/bin/env bash
# Run in Google Cloud Shell as a billing admin or via the manual Actions workflow.
# Never change existing budgets, IAM bindings, database tiers or app settings.
set -euo pipefail
project=gen-lang-client-0081910278
name="Estate AI - AILearning monthly spend"
# The billing APIs are disabled by default on some projects. Enable only
# these two services on the app project, using the caller's existing access.
enabled=$(gcloud services list --enabled --project="$project" --format='value(config.name)' --quiet)
for api in cloudbilling.googleapis.com billingbudgets.googleapis.com; do
  if ! grep -Fxq "$api" <<< "$enabled"; then
    gcloud services enable "$api" --project="$project" --quiet
  fi
done
account=$(gcloud billing projects describe "$project" --project="$project" --format='value(billingAccountName)' --quiet)
[[ "$account" == billingAccounts/* ]] || { echo 'No linked billing account visible.' >&2; exit 1; }
account=${account#billingAccounts/}
currency=$(gcloud billing accounts describe "$account" --project="$project" --format='value(currencyCode)' --quiet)
case "$currency" in
  INR) amount=500INR ;;
  USD) amount=5USD ;;
  *) echo 'Cannot verify INR or USD billing. No changes made.' >&2; exit 1 ;;
esac
flags=(--project="$project" --billing-account="$account" --quiet)
existing=$(gcloud billing budgets list "${flags[@]}" --filter="displayName=\"$name\"" --format='value(name)')
if [[ -n "$existing" ]]; then
  echo 'A budget already has this name. Review its scope and alerts in Billing. No changes made.'
  exit 0
fi
gcloud billing budgets create "${flags[@]}" --display-name="$name" \
  --filter-projects="projects/$project" --calendar-period=month --budget-amount="$amount" \
  --threshold-rule=percent=0.5 --threshold-rule=percent=0.9 --threshold-rule=percent=1.0 \
  --threshold-rule=percent=1.0,basis=forecasted-spend \
  --format='yaml(displayName,budgetFilter.projects,amount,thresholdRules)'
