# Builds the CLI and GUI with Blood (needs Clang 16+; the GUI needs Clang 19+ and wgpu-native v29).
BLOOD ?= blood
PREFIX ?= $(HOME)/.local

.PHONY: all cli gui test e2e check install clean
all: cli gui
cli:
	mkdir -p bin && $(BLOOD) build bloody_hell.main -o bin/bloody-hell
gui:
	mkdir -p bin && $(BLOOD) build bloody_hell_gui.main -o bin/bloody-hell-gui
test: cli
	$(BLOOD) test
e2e: cli
	tests/cli.sh bin/bloody-hell
check:
	$(BLOOD) check && $(BLOOD) lint
install: all
	install -Dm755 bin/bloody-hell $(PREFIX)/bin/bloody-hell
	install -Dm755 bin/bloody-hell-gui $(PREFIX)/bin/bloody-hell-gui
clean:
	rm -rf bin
