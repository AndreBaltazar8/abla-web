ABLAC_DIR := $(abspath ../ablac)
COMPILER := $(ABLAC_DIR)/build/ablac

.PHONY: check example clean

check:
	mkdir -p build
	$(COMPILER) build tests/framework.ab -o build/framework --fast --no-cache
	build/framework; test $$? -eq 42
	$(COMPILER) build tests/paths.ab -o build/paths --fast --no-cache
	build/paths; test $$? -eq 42
	$(COMPILER) build tests/worker.ab -o build/worker --fast --no-cache
	build/worker; test $$? -eq 42
	$(COMPILER) build tests/build_source.ab -o build/build-source --fast --no-cache
	build/build-source > build/generated.ab; test $$? -eq 42
	$(COMPILER) build build/generated.ab -o build/generated --fast --no-cache
	$(COMPILER) build tests/integrations.ab -o build/integrations --fast --no-cache
	build/integrations; test $$? -eq 42
	bash tests/consumer.sh "$(COMPILER)"

example:
	mkdir -p build
	$(COMPILER) build examples/basic/main.ab -o build/basic --fast --no-cache

clean:
	@if [ -d build ]; then gio trash build; fi
