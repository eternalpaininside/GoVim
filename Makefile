.DEFAULT_GOAL := help

GO ?= go
GOFMT ?= gofmt
FORCE ?= 0

ENGINE_DIR := engine
CI_RUNNER_DIR := tools/ci_runner

BENCHMARKS_DIR := $(ENGINE_DIR)/benchmarks

SHELL := /bin/bash

GO_MODULES := $(ENGINE_DIR) $(BENCHMARKS_DIR) $(CI_RUNNER_DIR)

BIN_DIR ?= $(CURDIR)/bin
ARTIFACTS_DIR ?= $(CURDIR)/artifacts

ENGINE_BINARY := $(BIN_DIR)/govim_engine
CI_RUNNER_BINARY := $(BIN_DIR)/ci_runner

JOBS ?= 2

# Testing configuration
COVERAGE_PROFILE := $(ARTIFACTS_DIR)/coverage.out
COVERAGE_HTML := $(ARTIFACTS_DIR)/coverage.html

# Benchmark configuration
CPU ?= 1,3,8
COUNT ?= 3
BENCHTIME ?= 1s
DURATION ?= 5s
TIMEOUT ?= 10m

SCENARIO ?= Mixed

TRANSPORT_PATTERN ?= ^BenchmarkTransports
REALISTIC_PATTERN ?= ^BenchmarkGoVimRealistic

# Profiling configuration
PROFILE_CPU ?= 3
PROFILE_DURATION ?= 10s

PROFILES_DIR := $(ARTIFACTS_DIR)/profiles

CPU_PROFILE := $(PROFILES_DIR)/$(SCENARIO)-cpu.out
MEM_PROFILE := $(PROFILES_DIR)/$(SCENARIO)-mem.out
TRACE_FILE := $(PROFILES_DIR)/$(SCENARIO)-trace.out

CPU_PROFILE_BINARY := $(PROFILES_DIR)/$(SCENARIO)-cpu.test
MEM_PROFILE_BINARY := $(PROFILES_DIR)/$(SCENARIO)-mem.test
TRACE_BINARY := $(PROFILES_DIR)/$(SCENARIO)-trace.test

# Phonies
.PHONY: help build clean
.PHONY: test test-race test-coverage
.PHONY: coverage-open
.PHONY: fmt fmt-check vet check lint

.PHONY: bench bench-transport bench-realistic
.PHONY: bench-realistic-race bench-save

.PHONY: profile-cpu profile-mem trace
.PHONY: profile-cpu-open profile-mem-open trace-open

.PHONY: deps deps-tidy deps-verify deps-check
.PHONY: security

.PHONY: build-ci-runner ci

# Defines
define FOREACH_GO_MODULES
	@for module in $(GO_MODULES); do \
		(cd "$$module" && $(1)) || \
		exit $$?; \
	done
endef

define GO_MODULES_ACTION
	$(call FOREACH_GO_MODULES,$(GO) $(1))
endef

define REQUIRE_TOOL
	@command -v "$(1)" >/dev/null 2>%1 || { \
			echo "Error: required tool '$(1)' not found" >&2; \
			exit 1; \
	}
endef

# Build
build:
	@mkdir -p "$(BIN_DIR)"; \
		cd $(ENGINE_DIR) && $(GO) build \
		-o "$(ENGINE_BINARY)" ./cmd/govim_engine

clean:
	@test "$(BIN_DIR)" = "$(CURDIR)/bin"
	@test "$(ARTIFACTS_DIR)" = "$(CURDIR)/artifacts"
	@echo "The following directories will be removed:"
	@echo "  $(BIN_DIR)"
	@echo "  $(ARTIFACTS_DIR)"
	@if [ "$(FORCE)" != "1" ]; then \
		printf "Are you sure? [y/N]: "; \
		read -r answer; \
		case "$$answer" in \
			y|Y|yes|YES) ;; \
			*) echo "Cleanup cancelled."; exit 0 ;; \
		esac; \
	fi; \
	rm -rf "$(BIN_DIR)" "$(ARTIFACTS_DIR)" && \
	echo "Cleanup completed."

# Testing
test:
	@$(call GO_MODULES_ACTION,test ./...)

test-race:
	@$(call GO_MODULES_ACTION,test -race -count=1  ./...)

test-coverage:
	@mkdir -p "$(ARTIFACTS_DIR)"; \
		cd $(ENGINE_DIR) && $(GO) test ./... \
			-covermode=atomic \
			-coverprofile="$(ARTIFACTS_DIR)/coverage.out"; \
		$(GO) tool cover \
			-html="$(ARTIFACTS_DIR)/coverage.out" \
			-o "$(ARTIFACTS_DIR)/coverage.html"

coverage-open:
	@test -f "$(COVERAGE_HTML)" || { \
		echo "Error: unsupported operating system: $$os" >&2; \
		exit 1; \
	}; \
	os=$$(uname -s) || exit $$?; \
		case "$$os" in \
			"Darwin") \
				open "$(COVERAGE_HTML)" \
				;; \
			"Linux") \
				xdg-open "$(COVERAGE_HTML)" \
				;; \
			*) \
				echo "Error: $$os unsupported" >&2; \
				exit 1; \
				;; \
		esac

# Code quality
fmt:
	$(call GO_MODULES_ACTION,fmt ./...)

fmt-check:
	@files="$$($(GOFMT) -l "$(ENGINE_DIR)")" || exit 1; \
	if [ -n "$$files" ]; then \
		echo "$$files"; \
		exit 1; \
	fi

vet:
	$(call GO_MODULES_ACTION,vet ./...)

check: fmt-check vet test build

lint:
	$(call REQUIRE_TOOL,golangci-lint)
	$(call FOREACH_GO_MODULES,golangci-lint run ./...)


# Benchmarks
bench: 
	$(MAKE) bench-transport
	$(MAKE) bench-realistic

bench-transport:
	@cd $(BENCHMARKS_DIR) && $(GO) test . \
		-run '^$$' \
		-bench '$(TRANSPORT_PATTERN)' \
		-benchmem \
		-benchtime=$(BENCHTIME) \
		-cpu=$(CPU) \
		-count=$(COUNT) \
		-timeout=$(TIMEOUT)

bench-realistic:
	@cd $(BENCHMARKS_DIR) && $(GO) test ./realistic/ \
		-run '^$$' \
		-bench '$(REALISTIC_PATTERN)' \
		-benchtime=1x \
		-cpu=$(CPU) \
		-count=$(COUNT) \
		-realistic-duration=$(DURATION) \
		-timeout=$(TIMEOUT)

bench-realistic-race:
	@cd $(BENCHMARKS_DIR) && $(GO) test -race ./realistic/ \
		-run '^$$' \
		-bench '$(REALISTIC_PATTERN)' \
		-benchtime=1x \
		-cpu=$(CPU) \
		-count=1 \
		-realistic-duration=$(DURATION) \
		-timeout=$(TIMEOUT)

bench-save:
	@mkdir -p "$(ARTIFACTS_DIR)"/benchmarks || exit $$?; \
		set -o pipefail; \
		timestamp=$$(date "+%Y-%m-%d_%H-%M-%S") || exit $$?; \
		filename="$$timestamp".out; \
		$(MAKE) bench-realistic 2>&1 | tee "$(ARTIFACTS_DIR)/benchmarks/$$filename"

# Profiling
profile-cpu:
	@mkdir -p "$(PROFILES_DIR)"; \
	cd $(BENCHMARKS_DIR) && $(GO) test ./realistic/ \
		-run '^$$' \
		-bench '^BenchmarkGoVimRealistic/$(SCENARIO)$$' \
		-benchtime=1x \
		-cpu=$(PROFILE_CPU) \
		-realistic-duration=$(PROFILE_DURATION) \
		-cpuprofile="$(CPU_PROFILE)" \
		-timeout=$(TIMEOUT) \
		-o "$(CPU_PROFILE_BINARY)"

profile-mem:
	@mkdir -p "$(PROFILES_DIR)"; \
	cd $(BENCHMARKS_DIR) && $(GO) test ./realistic/ \
		-run '^$$' \
		-bench '^BenchmarkGoVimRealistic/$(SCENARIO)$$' \
		-benchtime=1x \
		-cpu=$(PROFILE_CPU) \
		-realistic-duration=$(PROFILE_DURATION) \
		-memprofile="$(MEM_PROFILE)" \
		-timeout=$(TIMEOUT) \
		-o "$(MEM_PROFILE_BINARY)"

trace:
	@mkdir -p "$(PROFILES_DIR)"; \
	cd $(BENCHMARKS_DIR) && $(GO) test ./realistic/ \
		-run '^$$' \
		-bench '^BenchmarkGoVimRealistic/$(SCENARIO)$$' \
		-benchtime=1x \
		-cpu=$(PROFILE_CPU) \
		-realistic-duration=$(PROFILE_DURATION) \
		-trace="$(TRACE_FILE)" \
		-timeout=$(TIMEOUT) \
		-o "$(TRACE_BINARY)"

profile-cpu-open:
	@$(GO) tool pprof -http=127.0.0.1:8080 "$(CPU_PROFILE)"

profile-mem-open:
	@$(GO) tool pprof -http=127.0.0.1:8080 "$(MEM_PROFILE)"

trace-open:
	@$(GO) tool trace "$(TRACE_FILE)"

# Dependency
deps:
	@$(call GO_MODULES_ACTION,mod download)

deps-tidy:
	@$(call GO_MODULES_ACTION,mod tidy)

deps-verify:
	@$(call GO_MODULES_ACTION,mod verify)

deps-check:
	@$(call GO_MODULES_ACTION,mod tidy -diff)

# Security
security:
	@$(call REQUIRE_TOOL,govulncheck)
	@$(call FOREACH_GO_MODULES,govulncheck ./...)

# Continuous Integration
build-ci-runner:
	@mkdir -p "$(BIN_DIR)"; \
	$(GO) -C "$(CI_RUNNER_DIR)" build \
		-o "$(CI_RUNNER_BINARY)" ./cmd/runner;

ci: build-ci-runner
	@"$(CI_RUNNER_BINARY)" \
		-workers $(JOBS) \
		-root "$(CURDIR)" \
		-artifacts "$(ARTIFACTS_DIR)/ci"

# Help
help:
	@echo "GoVim development commands"
	@echo ""
	@echo "Build:"
	@echo "  build          Build GoVim engine"
	@echo "  clean          Remove generated artifacts"
	@echo ""
	@echo "Testing:"
	@echo "  test           Run Go tests"
	@echo "  test-race      Run tests with race detector"
	@echo "  test-coverage  Generate coverage report"
	@echo ""
	@echo "Code quality:"
	@echo "  fmt            Format Go source files"
	@echo "  fmt-check      Check source formatting"
	@echo "  vet            Run static analysis"
	@echo "  check          Run basic quality checks"
	@echo "  lint			Run Go code linter"
	@echo ""
	@echo "Benchmarks:"
	@echo "  bench                Run all benchmarks"
	@echo "  bench-transport      Run transport benchmarks"
	@echo "  bench-realistic      Run realistic benchmarks"
	@echo "  bench-realistic-race Run realistic benchmarks with race detector"
	@echo "  bench-save 		  Run and save realistic bench results"
	@echo ""
	@echo "Profiling:"
	@echo "  profile-cpu          Generate CPU profile"
	@echo "  profile-mem          Generate memory profile"
	@echo "  trace                Generate execution trace"
	@echo "  profile-cpu-open     Open CPU profile"
	@echo "  profile-mem-open     Open memory profile"
	@echo "  trace-open           Open execution trace"
	@echo ""
	@echo "Dependency management:"
	@echo "  deps           Download dependencies"
	@echo "  deps-tidy      Tidy Go modules"
	@echo "  deps-verify    Verify module dependencies"
	@echo "  deps-check     Check module consistency"
	@echo ""
	@echo "Security:"
	@echo "  security       Check for known vulnerabilities"
	@echo ""
	@echo "Continuous Integration:"
	@echo "  ci             Run the full CI pipeline"
