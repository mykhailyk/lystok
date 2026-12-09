# koa3ct: "Back to Kindle" - shuts Android down; the host launcher (koa3ct.sh) then gives the
# screen back to the Kindle UI without a Kindle reboot.
LOCAL_PATH := $(call my-dir)
include $(CLEAR_VARS)
LOCAL_MODULE_TAGS := optional
LOCAL_PACKAGE_NAME := Koa3Kindle
LOCAL_SRC_FILES := $(call all-java-files-under, src)
LOCAL_CERTIFICATE := platform
LOCAL_PRIVATE_PLATFORM_APIS := true
include $(BUILD_PACKAGE)
