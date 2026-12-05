TARGET := iphone:clang:latest:12.0
ARCHS := arm64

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

MWREESP_CFLAGS = -fobjc-arc -std=c++17 -Iinclude -O2 -fvisibility=hidden
MWREESP_CFLAGS += -Wno-deprecated-declarations -Wno-unused-function -Wno-unused-variable -Wno-error
MWREESP_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics Security
MWREESP_LIBRARIES = c++
MWREESP_LDFLAGS = -Wl,-not_for_dyld_shared_cache -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/library.mk