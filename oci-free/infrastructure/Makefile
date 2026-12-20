.DEFAULT_GOAL := help

.PHONY: help check diff apply

##help: @ This help
help:
	@fgrep -h "##" $(MAKEFILE_LIST)| sort | fgrep -v fgrep | tr -d '##'  | awk 'BEGIN {FS = ":.*?@ "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'

##check: @ Format check and validate
check:
	terraform fmt -check -recursive
	terraform validate

##diff: @ Terraform plan
diff:
	terraform plan

##apply: @ Terraform apply
apply:
	terraform apply
