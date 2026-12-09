# macstorage — developer tasks. End users never need this file.

SHELL := /bin/bash
LINT_FILES = dist/macstorage install.sh scripts/*.sh tests/run.sh tests/lib/*.sh tests/cases/*.sh

.PHONY: help build test test-dist lint check clean app app-release test-app

help:
	@echo "make build      assemble dist/macstorage, the single file that ships"
	@echo "make test       run the suite against the sources (bin/macstorage)"
	@echo "make test-dist  run the suite against the built file"
	@echo "make lint       shellcheck the built file, scripts and tests"
	@echo "make check      lint + test + test-dist — what CI runs"
	@echo "make app        build dist/MacStorage.app, the native Mac app (needs Xcode)"
	@echo "make app-release  the universal app and its zip, as a release ships it"
	@echo "make test-app   run the app's unit tests"
	@echo "make clean      remove dist/ and the app's build directory"

build:
	bash scripts/build.sh

test:
	bash tests/run.sh

test-dist: build
	MACSTORAGE_BIN=dist/macstorage bash tests/run.sh

# The built file is linted rather than the modules: shellcheck reads one file
# at a time and would report every variable shared between modules as unused.
lint: build
	shellcheck --severity=warning $(LINT_FILES)

check: lint test test-dist

app:
	bash scripts/build-app.sh

app-release:
	bash scripts/build-app.sh --universal --zip

test-app:
	swift test --package-path app

clean:
	rm -rf dist app/.build
