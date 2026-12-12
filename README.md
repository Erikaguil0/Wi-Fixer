# Wi-Fixer

A simple Bash script to create and toggle a **WPA2 Wi-Fi hotspot** on Linux for a **R36S** console equipped with a compatible Wi-Fi adapter. (I'm so sorry for the semi-vibecoding)

## Features

- **One-command toggle:** Starts the hotspot if it is off, or turns it off if it is already running.
- **Automatic profile setup:** Creates the connection profile if it does not exist yet (with confirmation prompt).
- **Wi-Fi interface picker:** Scans available Wi-Fi interfaces and displays their system name along with hardware details (such as Realtek PCI/USB adapters).
- **R36S-friendly WPA2:** Configures a classic WPA2-PSK (RSN / CCMP) hotspot for smooth compatibility.

## Requirements

- **Linux** with **NetworkManager** (`nmcli`) and **Bash**
- **Optional (for hardware names):** `pciutils` (`lspci`) and `usbutils` (`lsusb`)
- A Wi-Fi adapter (and driver) that supports **AP (Access Point)** mode
- An acces to internet, a second wifi interface, or other internet source.

> **Important:** This script relies on `NetworkManager`. Without it, the script will fail. During the process, NetworkManager restart. Don't do update, or downloads when you start or end the program.

## Usage

For run the script from your terminal:

```bash
sudo bash Wi-Fixer.sh
