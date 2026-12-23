$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit_only.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/base.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/virtual_ab_ota/vabc_features.mk)
$(call inherit-product, vendor/twrp/config/common.mk)
$(call inherit-product, device/lokmat/WP_C30_VP69_OLED/device.mk)

PRODUCT_NAME := twrp_WP_C30_VP69_OLED
PRODUCT_DEVICE := WP_C30_VP69_OLED
PRODUCT_BRAND := alps
PRODUCT_MANUFACTURER := alps
PRODUCT_MODEL := APPLLP 7 Pro
