CXX      := xcrun --sdk iphoneos clang++
ARCH     := arm64
MIN_IOS  := 13.0
OUT      := build/IL2CPPDumper.dylib

CXXFLAGS := -arch $(ARCH) -miphoneos-version-min=$(MIN_IOS) -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter
OBJCXXFLAGS := $(CXXFLAGS) -fobjc-arc
LDFLAGS  := -dynamiclib -framework Foundation -framework UIKit -framework CoreGraphics -framework QuartzCore -lz -install_name @rpath/IL2CPPDumper.dylib

CPP_SRCS := src/safe_mem.cpp src/zip_writer.cpp src/mhy_scanner.cpp src/mhy_dumper.cpp src/std_dumper.cpp
MM_SRCS  := src/overlay_ui.mm src/main.mm

CPP_OBJS := $(patsubst src/%.cpp,build/%.o,$(CPP_SRCS))
MM_OBJS  := $(patsubst src/%.mm,build/%.o,$(MM_SRCS))

.PHONY: all clean

all: $(OUT)

build:
	mkdir -p build

build/%.o: src/%.cpp | build
	$(CXX) $(CXXFLAGS) -c $< -o $@

build/%.o: src/%.mm | build
	$(CXX) $(OBJCXXFLAGS) -c $< -o $@

$(OUT): $(CPP_OBJS) $(MM_OBJS)
	$(CXX) $(OBJCXXFLAGS) $(LDFLAGS) $^ -o $@
	codesign -f -s - $@

clean:
	rm -rf build
