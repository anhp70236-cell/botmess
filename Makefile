# ── ESP Locator — Makefile (local build) ──────────────────────
# Build dylib cho arm64 iOS bằng Xcode command line tools.
# Yêu cầu: macOS + Xcode + iOS SDK.
#
# Cách dùng:
#   make            → build dylib
#   make clean      → xoá build output
#   make inject     → inject vào IPA (cần đặt IPA=path/to/game.ipa)

DYLIB_NAME   := ESPLocator
BUILD_DIR    := build
MIN_IOS      := 14.0
SDK          := $(shell xcrun --sdk iphoneos --show-sdk-path 2>/dev/null)

CXX          := xcrun -sdk iphoneos clang++
CXXFLAGS     := -arch arm64 \
                -shared \
                -isysroot $(SDK) \
                -miphoneos-version-min=$(MIN_IOS) \
                -std=c++17 \
                -fobjc-arc \
                -fmodules \
                -O2 \
                -DNDEBUG \
                -Isrc

FRAMEWORKS   := -framework Foundation \
                -framework UIKit \
                -framework CoreGraphics \
                -framework QuartzCore

SOURCES      := $(wildcard src/*.mm) $(wildcard src/*.c)
OUTPUT       := $(BUILD_DIR)/$(DYLIB_NAME).dylib

.PHONY: all clean inject

all: $(OUTPUT)
	@echo "✅ Built: $(OUTPUT)"
	@file $(OUTPUT)
	@ls -lh $(OUTPUT)

$(OUTPUT): $(SOURCES) | $(BUILD_DIR)
	$(CXX) $(CXXFLAGS) $(FRAMEWORKS) -o $@ $(SOURCES)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

clean:
	rm -rf $(BUILD_DIR)

inject:
ifndef IPA
	$(error Dùng: make inject IPA=path/to/game.ipa)
endif
	bash scripts/inject.sh "$(IPA)" "$(OUTPUT)"
