CXX ?= g++
PKG_CFLAGS := $(shell pkg-config --cflags hyprland)
CXXFLAGS := -std=gnu++23 -O2 -Wall -Wextra -Wno-unused-parameter -fPIC -shared $(PKG_CFLAGS)
TARGET := anserin_inf_zoom.so

all: $(TARGET)

$(TARGET): main.cpp CameraMath.hpp
	$(CXX) $(CXXFLAGS) main.cpp -o $(TARGET)

clean:
	rm -f $(TARGET)

.PHONY: all clean
