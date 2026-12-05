TARGET := iphone:clang:latest:12.0
ARCHS := arm64
DEBUG := 0
FINALPACKAGE := 1
include $(THEOS)/makefiles/common.mk
LIBRARY_NAME := mwr1074
mwr1074_FILES := src/esp_view.mm src/main.mm
mwr1074_FRAMEWORKS := UIKit Foundation QuartzCore CoreGraphics
mwr1074_CFLAGS := -fobjc-arc -O2 -Wall -Wno-unused-function -Wno-deprecated-declarations
mwr1074_CCFLAGS := -std=c++17 -fobjc-arc -O2 -Wall -Wno-unused-function -Wno-deprecated-declarations
mwr1074_LDFLAGS := -Wl,-segalign,4000
include $(THEOS_MAKE_PATH)/library.mk
