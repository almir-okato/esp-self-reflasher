# Boot swap download binary example with MCUboot

| Supported Targets | ESP32    | ESP32-S2 | ESP32-S3 | ESP32-C3 | ESP32-C6 |
| ----------------- | -------- | -------- | -------- | -------- | -------- |

## Overview

This project exemplifies how the IDF bootloader + IDF application can be migrated to another **target bootloader/OS/app** using the `esp-self-reflasher` Download reflashing image mode.

The **target bootloader** is the MCUboot Zephyr port and the **target app** is the signed Zephyr `hello_world` image for the matching Espressif board. Build both with sysbuild and install them into `example_bin_dir/` with:

```bash
../zephyr/build_target_images.sh
```

That script runs `west build -b <board> samples/hello_world --sysbuild` and copies `mcuboot/zephyr/zephyr.bin` to `mcuboot-<target>.bin` and `hello_world/zephyr/zephyr.signed.bin` to `zephyr-hello-<target>.signed.bin`.

The migration is achieved by updating (using IDF OTA system for instance) an IDF based system with this application (this project), which will download the target **reflashing images** through HTTP into a OTA partition, then copy them to the destination flash region.

This example makes two downloads, one for the **target app** and one for the **target bootloader**, so the staging partition does not need to hold both binaries at once. The application image is copied first. The bootloader image is copied last, because that erase covers the IDF partition table.

The running reflasher is linked into the Zephyr secondary slot, and the signed hello_world image is written straight into the primary slot at `0x20000`. MCUboot then boots that slot directly. A swap trailer is not required. The primary slot is 1344 KB on the ESP32 and ESP32-S3 AMP map and 1792 KB on the ESP32-S2, ESP32-C3, ESP32-C6 and ESP32-H2 map (`partitions_single.csv`, selected by `sdkconfig.defaults.<target>`). The bootloader region is `0x1000` (60 KB) on ESP32 and ESP32-S2, and `0x0` (64 KB) on the other targets. For more information about MCUboot, check the [MCUboot documentation](https://docs.mcuboot.com/).

### HTTP download limitation

Currently this example works with plain HTTP requests for downloading. HTTPS work is on progress.

### Workflow diagram

![Boot Swap Download Example](reflasher-download-example.png)

## How to use the example

### Configure the project

Open the project configuration menu (`idf.py menuconfig`).

In the `Example Configuration` menu:

* Configure the `Bootloader reflash configuration`:
    * Set the URL endpoint of the **target bootloader**. The format should be `http://<host-ip-address>:<host-port>/<bootloader-image-filename>`, e.g. `http://192.168.0.92:8070/mcuboot-esp32s3.bin`;
    * Set the destination address for the **target bootloader** (`0x0` on ESP32-S3, 64 KB);
    * Set the bootloader region size;
* Configure the `Application reflash configuration`:
    * Set the URL endpoint of the **target app**. The format should be `http://<host-ip-address>:<host-port>/<application-image-filename>`, e.g. `http://192.168.0.92:8070/zephyr-hello-esp32s3.signed.bin`;
    * Set the destination address for the **target application** (`0x20000`, the Zephyr primary slot);
    * Set the application slot size (`0x150000` on ESP32-S3);
* Optionally, set a target data partition name where the download will be placed. Note that the partition will be fetched by name, so it must exists, also important to notice that the partition will be **erased**;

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

### Running Local HTTP Server

After the project build, a HTTP server can be created locally for testing purposes. For instance:

* Python HTTP server:
    - Execute `python3 -m http.server 8070 --bind <host-ip>` in the directory with the **target reflashing images**. Bind the address of this computer on the same LAN as the board;
    - Use `http://<host-ip>:8070/<image-name>` as the download URL endpoint;
    - On the ESP32-S3 run the server log was:
    ``` bash
    $ cd ~/esp-idf/components/esp-self-reflasher/examples/boot_swap_download_example/example_bin_dir
    $ python3 -m http.server 8070 --bind 192.168.0.92
    Serving HTTP on 192.168.0.92 port 8070 (http://192.168.0.92:8070/) ...
    192.168.0.194 - - [08/Dec/2026 23:15:53] "GET /zephyr-hello-esp32s3.signed.bin HTTP/1.1" 200 -
    192.168.0.194 - - [08/Dec/2026 23:15:59] "GET /mcuboot-esp32s3.bin HTTP/1.1" 200 -
    ```

### Example Output

On an ESP32-S3 with octal flash, running ESP-IDF v6.0, the reflasher connected to the 2.4 GHz AP, downloaded the signed Zephyr image (135812 bytes) into `ota_0` and copied it to `0x20000`, then downloaded MCUboot (49552 bytes) and copied it to `0x0`. The bootloader copy is last because that erase covers the IDF partition table. After reboot Zephyr prints `Hello World!` and the board name. MCUboot itself is built with logging disabled.

```
I (84) boot:  3 factory          factory app      00 00 00170000 00150000
I (91) boot:  4 ota_0            OTA app          00 10 002c0000 00140000
I (478) boot_swap_download_example: Self Reflasher example app_main start
I (7938) example_connect: Got IPv4 event: Interface "example_netif_sta" address: 192.168.0.194
I (7978) self_reflasher: src_start 0x002c0000 src_end 0x00400000 dest_start 0x00020000 dest_end 0x00170000
I (14028) self_reflasher: Total downloaded binary length: 135812 (0x21284)
I (14028) self_reflasher: Starting copy 0x00021284 bytes from address 0x002c0000 to address 0x00020000
I (19848) self_reflasher: Data copied from partition address 0x002c0000 offset 0x00000000 to region: 0x00020000
I (20128) self_reflasher: Total downloaded binary length: 49552 (0xc190)
I (20138) self_reflasher: Starting copy 0x0000c190 bytes from address 0x002e1284 to address 0x00000000
I (20518) self_reflasher: Data copied from partition address 0x002c0000 offset 0x00021284 to region: 0x00000000
I (20518) boot_swap_download_example: MCUboot+Image overwritting succeed, Rebooting...
*** Booting Zephyr OS build v4.5.0-6307-g6bb797528607 ***
Hello World! esp32s3_devkitc/esp32s3/procpu
```
