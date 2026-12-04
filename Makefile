TARGET := iphone:clang:latest:14.0
ARCHS = arm64

include $(THEOS)/makefiles/common.mk

# dylib مستقل بدون Substrate / ElleKit (للحقن بدون جيلبريك)
LIBRARY_NAME = AflatoonKurdi

AflatoonKurdi_FILES = Tweak.m
AflatoonKurdi_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
AflatoonKurdi_FRAMEWORKS = UIKit Foundation QuartzCore AudioToolbox
AflatoonKurdi_USE_SUBSTRATE = 0
AflatoonKurdi_LDFLAGS += -Wl,-not_for_dyld_shared_cache -Wl,-dead_strip_dylibs

include $(THEOS_MAKE_PATH)/library.mk
