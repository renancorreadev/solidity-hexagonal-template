# Local gates, the same as CI. `make check` before every pull request; `make sec` runs the security tools in the
# solidity-security-toolbox image (Docker), `make report` writes .sec/report.html.
SEC_IMAGE ?= ghcr.io/renancorreadev/solidity-security-toolbox@sha256:63866be84c4ff2b217eaf02493bd7c7e7d7fe106c1e873f453c6bbc7dc136ca3
PROFILE ?= pr
DOCKER_RUN = docker run --rm -v "$(CURDIR):/work" $(SEC_IMAGE)

.PHONY: check fmt lint build test coverage sec sec-shell report

check: fmt lint build test

fmt:
	forge fmt --check

lint:
	forge lint --deny warnings

build:
	forge build --sizes

test:
	FOUNDRY_PROFILE=ci forge test

coverage:
	forge coverage --report summary --no-match-coverage "(test|script)/"

sec:
	$(DOCKER_RUN) run --profile $(PROFILE)

report:
	$(DOCKER_RUN) report

sec-shell:
	docker run --rm -it -v "$(CURDIR):/work" --entrypoint bash $(SEC_IMAGE)
