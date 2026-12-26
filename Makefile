TARGET := iphone:clang:latest:10.0
ARCHS := arm64
INSTALL_TARGET_PROCESSES := AIOutfit

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := ModelBootstrap
ModelBootstrap_FILES := ModelBootstrap.m
ModelBootstrap_CFLAGS := -fobjc-arc
ModelBootstrap_FRAMEWORKS := Foundation
ModelBootstrap_PRIVATE_FRAMEWORKS :=
ModelBootstrap_LIBRARIES :=

include $(THEOS_MAKE_PATH)/tweak.mk
