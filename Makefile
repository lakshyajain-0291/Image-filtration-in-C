CC      ?= gcc
CFLAGS  ?= -std=c11 -O2 -Wall -Wextra -Werror
SAN     := -fsanitize=address,undefined -fno-omit-frame-pointer
LDLIBS  := -lm
BIN     := imgfilter
OUT     := build/check

.PHONY: all clean check golden

all: $(BIN)

$(BIN): main.c filters.h read_write_header.h structure.h
	$(CC) $(CFLAGS) $< -o $@ $(LDLIBS)

FILTERS := orig gray blur sharp edge reflect negative

# Runs every filter on every sample under AddressSanitizer/UBSan, compares the
# outputs with tests/golden.sha256, checks that "orig" reproduces a padded image
# and a top-down image byte for byte, that an 8-bit BMP is rejected, and that the
# interactive menu works.
check: main.c filters.h read_write_header.h structure.h
	@rm -rf $(OUT) && mkdir -p $(OUT)
	$(CC) $(CFLAGS) -g $(SAN) $< -o $(OUT)/$(BIN)-asan $(LDLIBS)
	@set -e; for f in samples/*.bmp samples/*.BMP; do \
	  base=$$(basename "$$f"); base=$${base%.*}; \
	  for flt in $(FILTERS); do \
	    $(OUT)/$(BIN)-asan $$flt "$$f" $(OUT)/$$base.$$flt.bmp > /dev/null; \
	  done; \
	  echo "ok  $$f"; \
	done
	@cd $(OUT) && sha256sum -c --quiet ../../tests/golden.sha256 && echo "ok  outputs match tests/golden.sha256"
	@cmp samples/gradient_61x37.bmp $(OUT)/gradient_61x37.orig.bmp && echo "ok  round-trip"
	@$(OUT)/$(BIN)-asan orig samples/top-down/top_down_3x2.bmp $(OUT)/top_down_3x2.orig.bmp > /dev/null
	@cmp samples/top-down/top_down_3x2.bmp $(OUT)/top_down_3x2.orig.bmp && echo "ok  top-down round-trip"
	@if $(OUT)/$(BIN)-asan gray samples/unsupported/gray8.bmp $(OUT)/x.bmp > /dev/null 2>&1; then \
	  echo "FAIL 8-bit BMP was accepted"; exit 1; else echo "ok  8-bit BMP rejected"; fi
	@cp samples/snail.bmp $(OUT)/menu.bmp
	@printf '%s\n4\n' $(OUT)/menu.bmp | $(OUT)/$(BIN)-asan > /dev/null
	@cmp $(OUT)/menu_edge.bmp $(OUT)/snail.edge.bmp && echo "ok  interactive menu"

# Regenerate the golden hashes after an intended change to a filter.
golden: $(BIN)
	@rm -rf $(OUT) && mkdir -p $(OUT)
	@for f in samples/*.bmp samples/*.BMP; do \
	  base=$$(basename "$$f"); base=$${base%.*}; \
	  for flt in $(FILTERS); do ./$(BIN) $$flt "$$f" $(OUT)/$$base.$$flt.bmp > /dev/null; done; \
	done
	@cd $(OUT) && sha256sum *.bmp > ../../tests/golden.sha256 && echo "wrote tests/golden.sha256"

clean:
	rm -rf $(BIN) build
