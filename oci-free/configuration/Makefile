.DEFAULT_GOAL := help

.PHONY: help diff check apply

##help: @ This help
help:
	@fgrep -h "##" $(MAKEFILE_LIST)| sort | fgrep -v fgrep | tr -d '##'  | awk 'BEGIN {FS = ":.*?@ "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'

##check: @ Playbook syntax check
check:
	ansible-playbook -i inventory.ini playbook.yml --syntax-check

##diff: @ Playbook diff
diff:
	ansible-playbook -i inventory.ini playbook.yml --check --diff
	
##apply: @ Playbook apply
apply:
	ansible-playbook -i inventory.ini playbook.yml