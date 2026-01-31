# Makefile for Odin POSIX Threads and Synchronization Examples
# Compiles all examples into the bin/ directory

ODIN := odin
ODIN_FLAGS := -file
BIN_DIR := bin

# Get all .odin source files
SOURCES := $(wildcard *.odin)
# Generate binary names (remove .odin extension)
BINARIES := $(patsubst %.odin,$(BIN_DIR)/%,$(SOURCES))

.PHONY: all clean test help

# Default target: build all
all: $(BIN_DIR) $(BINARIES)

# Create bin directory
$(BIN_DIR):
	mkdir -p $(BIN_DIR)

# Compile each .odin file to bin/
$(BIN_DIR)/%: %.odin | $(BIN_DIR)
	@echo "Compiling $<..."
	@$(ODIN) build $< $(ODIN_FLAGS) -out:$@

# Run all tests
test: all
	@echo "Running all examples..."
	@passed=0; failed=0; \
	for bin in $(BIN_DIR)/*; do \
		name=$$(basename $$bin); \
		echo -n "Testing $$name... "; \
		if timeout 60 $$bin > /dev/null 2>&1; then \
			echo "✓ PASS"; \
			passed=$$((passed + 1)); \
		else \
			echo "✗ FAIL"; \
			failed=$$((failed + 1)); \
		fi; \
	done; \
	echo ""; \
	echo "Results: $$passed passed, $$failed failed"

# Run a specific example (usage: make run NAME=01_hello_thread)
run: $(BIN_DIR)/$(NAME)
	@$(BIN_DIR)/$(NAME)

# Clean build artifacts
clean:
	rm -rf $(BIN_DIR)

# Help
help:
	@echo "Odin Threading Examples - Makefile"
	@echo ""
	@echo "Usage:"
	@echo "  make          - Build all examples"
	@echo "  make all      - Build all examples"
	@echo "  make test     - Build and run all examples"
	@echo "  make run NAME=01_hello_thread - Run a specific example"
	@echo "  make clean    - Remove compiled binaries"
	@echo "  make help     - Show this help"
	@echo ""
	@echo "Examples are compiled to: $(BIN_DIR)/"
