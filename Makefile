TARGET := iphone:clang:latest:15.0
ARCHS  := arm64 arm64e

# Ten process cua game (doi neu bundle khac)
INSTALL_TARGET_PROCESSES = MiniWorldRoyale

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = MWREESP

MWREESP_FILES = \
	src/main.mm \
	src/il2cpp.mm \
	src/esp.mm \
	src/overlay.mm \
	src/menu.mm \
	src/config.mm \
	src/stealth.mm \
	src/hook_arm64.mm

MWREESP_CFLAGS  = -fobjc-arc -std=c++17 -Iinclude -O2 -fvisibility=hidden
MWREESP_CFLAGS += -Wno-deprecated-declarations -Wno-unused-function
MWREESP_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics
MWREESP_LDFLAGS = -undefined dynamic_lookup

MWREESP_USE_SUBSTRATE = 0
ADDITIONAL_CFLAGS += -Wno-error -Wno-unused-variable
include $(THEOS_MAKE_PATH)/library.mk

# --- build nhanh cho sideload (dylib tran, khong deb) ---
after-stage::
	@echo "→ deb: .theos/_/Library/MobileSubstrate/DynamicLibraries/MWREESP.dylib"

ADDITIONAL_CFLAGS += -Wno-error -Wno-unused-variable -Wno-error=unused-variable
