ARCHS = arm64
TARGET = iphone:clang:16.5:15.0
INSTALL_TARGET_PROCESSES = SpringBoard
include $(THEOS)/makefiles/common.mk
TWEAK_NAME = ClearGlyph
ClearGlyph_FILES = Tweak.x
ClearGlyph_CFLAGS = -fobjc-arc
ClearGlyph_FRAMEWORKS = UIKit CoreGraphics
include $(THEOS_MAKE_PATH)/tweak.mk