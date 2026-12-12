# Модули платформы, которые стоковый vendor.img 305 содержал в разделе, а наше дерево не ставило.
#
# Как список появился (27.11, после первого собранного образа): образ собрался и влез, но аудит
# зависимостей — DT_NEEDED по всем ELF образа против того, что есть в образе и в system/ — показал
# 98 библиотек, которые не разрешаются нигде, и 28 бинарников, которые не загрузились бы: composer@3.2/
# 3.3/3.4 и allocator-V2 (без них SurfaceFlinger не получает графический HAL, то есть экрана нет),
# audio.service-aidl.mediatek, camerahalserver, sensors, bluetooth-service-mediatek, hostapd,
# nfc-service-tms, usb, mtkpower, vibrator.
#
# Причина: `vendor-blobs/list.py` исключает эти пути из блобов (`FROM_SOURCE`) на том основании, что
# «их ставит платформа». Платформа ставит их только как зависимость (required) vendor-модуля —
# PRODUCT_PACKAGES для `vendor_available: true` даёт лишь system-вариант (проверено 27.11: после
# прогона с 98 модулями в PRODUCT_PACKAGES в ninja не было ни одного vendor-пути, интермедиатов
# vendor-варианта тоже; из 98 поставились 9 — те, что `vendor: true`). Поэтому библиотеки идут через
# `shared_libs` модулей-держателей emerald_vendor_deps_* (vendor/xiaomi/emerald-platform-deps), а
# здесь — только сервисы и сами держатели. `required` для этого не годится (28.11): он ставит
# system-вариант, и 89 библиотек уехали в /system/lib64.
#
# Правило на будущее: сюда попадает модуль только при доказанной нужде — его soname есть в DT_NEEDED
# файлов раздела (аудит: scripts/vendor-needed.py в emerald-build), а не «на всякий случай».

# Сервисы и демоны раздела: сток их содержал, у нас не было ни бинарника, ни init-скрипта.
# Без vndservicemanager не поднимается ни один vendor-HAL (это менеджер сервисов раздела), без
# hostapd нет wifi. Найдено 27.11 вторым аудитом — по init-скриптам образа: сервис
# есть, бинарника нет.
# wpa_supplicant (B77, 08.12): платформенный бинарник отсюда убран — он не может открыть
# /data/vendor/wifi/wpa/wpa_supplicant.conf под стоковым rc (тот запускает root и ждёт, что MTK-
# бинарник сам сбросит привилегии до wifi), Wi-Fi не включался (отчёт B76). Бинарник и его VINTF-
# фрагмент снова стоковые, из блобов; модули платформы выключены в форке external/wpa_supplicant_8.
# Wi-Fi HAL (задача 55): платформенного android.hardware.wifi-service-lazy (AIDL V4) здесь больше
# нет — он ставил V4-бинарник и V4-VINTF-фрагмент, а его libwifi-hal.so 33 552 Б оказалась заглушкой
# (HAL падал на "Can not initialize the vendor function pointer table"). Сток 305 держит тот же
# бинарник как AIDL V3 с настоящей MTK libwifi-hal.so 356 784 Б; всё вернулось блобами
# (vendor-blobs/list.py). Проверено на телефоне 01.12: RUNTIME PASS.
# thermal-HAL здесь больше нет (28.11): платформенный android.hardware.thermal-service.mediatek ставил
# свой VINTF-фрагмент рядом со стоковым thermal-mediatek.xml — оба IThermal/default @3, libvintf
# отверг манифест устройства целиком (NULL VINTF MANIFEST, все vendor-HAL — SIGABRT). Бинарник,
# rc и фрагмент теперь стоковые, из блобов (vendor-blobs/list.py, путь ушёл из FROM_SOURCE).
# chipinfo (28.11, ревьювер install): /bin/chipinfo в FROM_SOURCE, а модуля не было в PRODUCT_PACKAGES —
# образ остался со стоковым chipinfo_init.rc и без скрипта; `wait_for_prop ro.vendor.soc.model_ready 1`
# без таймаута повесил бы init на post-fs-data. Стоковый скрипт = hardware/mediatek/chipinfo/chipinfo.sh,
# rc модуля = стоковому слово в слово (стоковый rc снят из блобов, list.py).
PRODUCT_PACKAGES += \
    android.hardware.drm-service.clearkey \
    chipinfo \
    android.hardware.ir-service.example \
    android.hardware.memtrack-service.mediatek \
    android.hardware.nfc2-service.nxp \
    android.hardware.sensors-service.multihal \
    vndservicemanager \
    wlan_assistant

# Тянут в /vendor 178 библиотек из DT_NEEDED файлов раздела (по одной в shared_libs на модуль,
# разрядности — ровно нужные образу; транзитивные зависимости soong ставит сам). Модулей 178, а не один:
# soong запрещает графу зависеть от двух версий одного aidl_interface, проверка транзитивная —
# 17:14 упало на audio.effect V2+V3, 17:20 на graphics.common V6+V7, где V7 пришёл транзитивно.
# 177 — из аудита DT_NEEDED; 180-й добавлен в B77: стоковый wpa_supplicant (блоб) импортирует
# android.hardware.wifi.supplicant-V4-ndk.so и libkeystore-engine-wifi-hidl.so, а платформенный
# бинарник, который их тянул, выключен.
# Сами модули живут в vendor/xiaomi/emerald-platform-deps/ — не в этом дереве: зависимости
# (libhidltransport, libhwbinder, libmnl) объявляют visibility //vendor:__subpackages__, а у нас
# здесь soong_namespace, и soong падал на анализе. Каталог вне git-проектов: переживает repo sync,
# копии файлов — scripts/templates/vendor-platform-deps в emerald-build; если его удалить, сборка
# упадёт на «module emerald_vendor_deps_1 not found».
# NOTE (EvoX first build): emerald_vendor_deps_1..180 removed because
# vendor/xiaomi/emerald-platform-deps is absent; re-add after vendor DT_NEEDED audit.

# Камера (B20): android.hardware.camera.common заморожен на V2 в форке hardware/interfaces
# (emerald-lineage, ветка main) — только после заморозки платформа собирает vendor-вариант V2,
# которого требует блоб libmtkcam_hal_aidl_common.so (DT_NEEDED camera.common-V2-ndk.so).
# Заморозки мало: в /vendor библиотеку кладёт `shared_libs` vendor-модуля-держателя (emerald_vendor_deps_*).
# Стоковая V2-библиотека побайтово равна V1, поэтому V2 заморожен без изменений API. Блоб на этот
# путь класть нельзя — платформа держит правило на тот же файл.
