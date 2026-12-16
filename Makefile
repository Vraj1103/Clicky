SHELL := /bin/bash

.PHONY: build run install universal test doctor tour

build:
	./scripts/build.sh

run: build
	open dist/Cuefin.app --args --show

install: build
	./scripts/install.sh

universal:
	./scripts/build.sh --universal

test:
	swift test
	python3 Tests/Integration/provider_roundtrip.py

doctor:
	./scripts/doctor.sh

tour:
	python3 scripts/build-tour.py
