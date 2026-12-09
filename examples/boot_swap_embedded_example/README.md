# Boot swap embedded binary example with MCUboot

| Supported Targets | ESP32    | ESP32-S2 | ESP32-S3 | ESP32-C3 | ESP32-C6 | ESP32-H2 |
| ----------------- | -------- | -------- | -------- | -------- | -------- | -------- |

## Overview

This project exemplifies how the IDF bootloader + IDF application can be migrated to another **target bootloader/OS/app** using the `esp-self-reflasher` Embedded reflashing image mode.

The migration is achieved by updating (using IDF OTA system for instance) an IDF based system with this application (this project), which will perform the overwritting of the system.

The **target bootloader** is the MCUboot Zephyr port and the **target app** is Zephyr `hello_world` for the matching Espressif board. Both are produced by one sysbuild:

```bash
# from a Zephyr workspace, or run the helper which does this for every
# example target and installs the images under example_bin_dir/
../zephyr/build_target_images.sh
```

The helper runs, for example:

```bash
west build -b esp32s3_devkitc/esp32s3/procpu samples/hello_world --sysbuild
```

That writes `mcuboot/zephyr/zephyr.bin` and the signed app `hello_world/zephyr/zephyr.signed.bin`. The helper pads MCUboot with `0xFF` up to the primary slot and appends the signed app, producing `example_bin_dir/zephyr_hello_<target>.merged.bin`. Copying that blob to the bootloader offset places MCUboot in the Zephyr boot partition and hello_world in slot0 (`0x20000`).

The running reflasher is linked into the Zephyr secondary slot (`factory` in `partitions.csv`), so the copy does not erase its own instructions. On ESP32 and ESP32-S3 that slot starts at `0x170000` (AMP map). On ESP32-S2, ESP32-C3, ESP32-C6 and ESP32-H2 it starts at `0x1e0000` (`partitions_single.csv`, selected by `sdkconfig.defaults.<target>`). After reboot MCUboot finds a valid image in the primary slot and boots it. No swap trailer is required.

### Workflow diagram

![Boot Swap Embedded Example](reflasher-embedded-example.png)

## How to use the example

### Configure the project

Open the project configuration menu (`idf.py menuconfig`).

In the `Example Configuration` menu:

* Set the directory where the **reflashing image** is placed;
* Set the name of **reflashing image** filename;
* Set the destination address where the **reflashing image** will be finally copied to. This example considers the bootloader offset in flash as it is overwritting the bootloader;
* Set the destination region size. This covers the flash from the bootloader offset through the end of the Zephyr primary slot (`0x170000` on the AMP map, `0x1e0000` on the single-core map);

### Build and flash

Considering the goal of the example, the project may be built using:

```CMake
idf.py build
```

And sent through a firmware update method, for instance using the IDF OTA system.

However, to simply run locally, type the following command:

```CMake
idf.py -p PORT flash monitor
```

(To exit the serial monitor, type ``Ctrl-]``.)

See the [Getting Started Guide](https://docs.espressif.com/projects/esp-idf/en/stable/esp32/index.html) for full steps to configure and use ESP-IDF to build projects.

### Example Output

After the mentioned hypothetical update or the local flash, the application copies the embedded image (MCUboot Zephyr port plus the signed Zephyr `hello_world`) to the bootloader offset and reboots. MCUboot then starts the application, which prints `Hello World!` followed by the board name (`CONFIG_BOARD_TARGET`). On ESP32-S3 the Zephyr port logs through UART0. MCUboot itself is built with logging disabled.

On an ESP32-S3 with octal flash, the reflasher log ends like this and Zephyr comes up after the reset:

```
I (352) boot_swap_embedded_example: Boot swap embedded bin example start
I (6292) self_reflasher: Starting copy 0x00041284 bytes from address 0x001773bc to address 0x00000000
I (8662) self_reflasher: Data copied from address 0x001773bc to region: 0x00000000
I (8662) boot_swap_embedded_example: Overwritting succeed, Rebooting...
...
*** Booting Zephyr OS build v4.5.0-6307-g6bb797528607 ***
Hello World! esp32s3_devkitc/esp32s3/procpu
```
