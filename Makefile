SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c

ALPINE_VERSION ?= 3.22
DEBIAN_VERSION ?= trixie
export ALPINE_VERSION DEBIAN_VERSION

.PHONY: build
build: build-alpine

.PHONY: build-alpine
build-alpine:
	docker compose build kdc-alpine

.PHONY: build-debian
build-debian:
	docker compose build kdc-debian

.PHONY: build-all
build-all: build-alpine build-debian

.PHONY: up
up:
	docker compose up -d kdc-alpine

.PHONY: up-debian
up-debian:
	docker compose --profile debian up -d kdc-debian

.PHONY: down
down:
	docker compose --profile '*' down

.PHONY: logs
logs:
	docker compose logs -f

.PHONY: shell
shell:
	docker compose exec kdc-alpine /bin/bash

.PHONY: shell-debian
shell-debian:
	docker compose --profile debian exec kdc-debian /bin/bash
