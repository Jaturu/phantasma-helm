# Recipes use ">" instead of tabs (paste-safe), requires GNU make 3.82+.
.RECIPEPREFIX = >

CHART   := charts/phantasma
VERSION := $(shell awk '/^version:/ {print $$2}' $(CHART)/Chart.yaml)

.PHONY: version lint docs docs-check test test-unit test-schema lint-files test-all

version:            ## Print the chart version
> @echo $(VERSION)

lint:               ## helm lint with the minimal values
> helm lint $(CHART) -f tests/values/default.yaml

docs:               ## Regenerate the chart README from values.yaml
> helm-docs --chart-search-root charts

docs-check: docs    ## Fail if the committed chart README is out of date
> git diff --exit-code -- $(CHART)/README.md

test: lint test-unit test-schema   ## Fast checks: no image, no cluster

test-unit:          ## Template unit tests (helm-unittest plugin)
> helm unittest $(CHART)

test-schema:        ## Validate rendered scenarios with kubeconform
> tests/schema.sh

lint-files:         ## shellcheck the scripts
> shellcheck -S warning tests/*.sh scripts/*.sh

test-all: test lint-files docs-check   ## Everything
