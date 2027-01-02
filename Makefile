# The one interface for humans, agents and CI. `make help` lists it.
# Every target an agent needs is also in project.yaml (commands), and CI
# runs these same targets, so "passes locally" and "passes in CI" agree.

COBC     ?= cobc
COBFLAGS ?= -Wall -Werror
PYTHON   ?= python3
# GnuCOBOL's default C flags repeat -D_FORTIFY_SOURCE and gcc warns about it.
export COB_CFLAGS ?= -pipe -std=gnu17

BIN := build/cobsentry-example
SDK := build/libcobsentry.a
SDK_OBJ := build/CSVALID.o build/SENTRYIO.o build/COBSENTRY.o build/io.o
COPYBOOK := $(wildcard src/copy/*.cpy)
FLAGS := -static -I src/copy $(COBFLAGS)

.DEFAULT_GOAL := help
.PHONY: help setup build test test-fast unit property golden lint format \
        format-check check-architecture check-project check-specs \
        check-standard check-workflows check-tools docs mutation coverage \
        validate eval-list eval-selfcheck report clean update-cutlass \
        sync-agents

help: ## list the targets
	@grep -hE '^[a-z-]+( [a-z-]+)*:.*## ' $(MAKEFILE_LIST) | \
	  awk -F':.*## ' '{printf "  make %-22s %s\n", $$1, $$2}'

setup: ## check the toolchain, install what's missing (idempotent)
	@scripts/setup.sh

build: $(BIN) ## compile the static SDK and example

build/%.o: src/lib/%.cbl $(COPYBOOK)
	@mkdir -p build
	$(COBC) -c $(FLAGS) -o $@ $<

build/%.o: src/platform/%.cbl $(COPYBOOK)
	@mkdir -p build
	$(COBC) -c $(FLAGS) -o $@ $<

build/%.o: src/sdk/%.cbl $(COPYBOOK)
	@mkdir -p build
	$(COBC) -c $(FLAGS) -o $@ $<

build/io.o: adapters/linux/io.c
	@mkdir -p build
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c11 -Wall -Wextra -Werror -c -o $@ $<

$(SDK): $(SDK_OBJ)
	$(AR) rcs $@ $^

$(BIN): src/app/SENTRYDEMO.cbl $(SDK)
	$(COBC) -x $(FLAGS) -o $@ $< $(SDK) -lcurl

build/sdkdrive: tests/integration/SDKDRIVE.cbl $(SDK)
	$(COBC) -x $(FLAGS) -o $@ $< $(SDK) -lcurl

test: ## every test suite: unit, property, golden
	@scripts/test.sh

test-fast: ## the same suites with fewer property cases (mutation runs this)
	@PROP_CASES=$${PROP_CASES:-1000} scripts/test.sh

unit property golden: ## one suite
	@scripts/test.sh $@

lint: ## COBOL lint (layout, style, cobc -Werror) and the repo checks
	@scripts/lint.sh

format: ## rewrite sources into the house format
	@$(PYTHON) tools/cobol_fmt.py

format-check: ## fail if make format would change anything
	@$(PYTHON) tools/cobol_fmt.py --check

check-project: ## project.yaml matches its schema and the tree
	@$(PYTHON) tools/project.py

check-architecture: ## the COPY/CALL graph obeys project.yaml
	@mkdir -p build
	@$(PYTHON) tools/check_architecture.py --json build/architecture.json

check-specs: ## every spec test case has a test
	@$(PYTHON) tools/check_specs.py

check-standard: ## the repo meets STANDARD.md (standard.yaml)
	@$(PYTHON) tools/check_standard.py

check-workflows: ## actions pinned to SHAs, least-privilege permissions
	@$(PYTHON) tools/check_workflows.py

check-tools: ## the checks' own tests
	@$(PYTHON) -m unittest discover -s tools/tests -t . -q

docs: ## regenerate generated docs (docs/architecture.mmd)
	@$(PYTHON) tools/check_architecture.py --write-docs

sync-agents: ## regenerate .claude/skills and .claude/agents from their sources
	@$(PYTHON) tools/sync_agents.py

mutation: ## mutation testing of src/lib; fails under quality.mutation.min_score
	@$(PYTHON) tools/mutate.py

coverage: ## line coverage with cobcov (needs Rust and cobol2rust; CI has them)
	@scripts/coverage.sh

validate: ## every required check, in CI's order; run before every PR
	@scripts/validate.sh

eval-list: ## the agent evaluation tasks
	@$(PYTHON) tools/eval.py list

eval-selfcheck: ## each eval fails before its fix and passes after it
	@$(PYTHON) tools/eval.py selfcheck

report: ## write an agent run report: make report AGENT=... MODEL=... TASK=...
	@$(PYTHON) tools/agent_report.py write

update-cutlass: ## re-vendor cutlass at its newest commit
	@scripts/update-cutlass.sh

clean: ## remove build output
	rm -rf build

build/faults.o: tests/integration/faults.c
	@mkdir -p build
	$(CC) -Wall -Wextra -Werror -std=c11 -c -o $@ $<

build/faultdrive: tests/integration/SDKDRIVE.cbl build/faults.o $(SDK)
	$(COBC) -x $(FLAGS) -Q '-Wl,--wrap=CSPOST,--wrap=CSCLOCK,--wrap=getrandom' \
	  -o $@ $^ -lcurl

build/tlsdrive: tests/integration/SDKDRIVE.cbl tests/integration/trust.c $(SDK)
	$(CC) $(CPPFLAGS) $(CFLAGS) -std=c11 -Wall -Wextra -Werror -c -o build/trust.o tests/integration/trust.c
	$(COBC) -x $(FLAGS) -Q '-Wl,--wrap=curl_easy_init' -o $@ $< build/trust.o $(SDK) -lcurl

.PHONY: transport
transport: build build/tlsdrive build/sdkdrive build/faultdrive ## TLS and encoder boundary tests
	python3 tests/integration/bounds.py
	python3 tests/integration/tls.py
