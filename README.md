# NVIDIA 580.x Fix for ZorinOS

Automated fix for NVIDIA 580.x driver crashes on ZorinOS Optimus laptops.

## Problem

NVIDIA 580.x drivers crash after 30-60 minutes of browser video playback with error:
```
Unable to determine the device handle for GPU 0000:01:00.0: Unknown Error
```

**Root cause:** Power management bugs in 580.x series causing race conditions.

## Solution

Disables problematic power management while maintaining full GPU functionality.

**Trade-off:** +2-5W power consumption for complete stability.

## Compatibility

- **OS:** ZorinOS 17.x, 18.x (Ubuntu 22.04/24.04 base)
- **Hardware:** Optimus laptops (Intel/AMD iGPU + NVIDIA dGPU)
- **Driver:** NVIDIA 580.x series
- **Tested:** RTX 3050 Laptop GPU

## Quick Start

```bash
# Download and run
wget https://github.com/skardziejonek/NVIDIA-580.x-Fix-for-ZorinOS/releases/download/main/nvidia-580-fix-for-zorinos.sh
chmod +x nvidia-580-fix-for-zorinos-v1.1.sh
sudo ./nvidia-580-fix-for-zorinos-v1.1.sh

# Reboot
sudo reboot

# Verify
nvidia-status
```

## What It Does

1. Disables `NVreg_PreserveVideoMemoryAllocations` (causes crashes)
2. Disables `NVreg_DynamicPowerManagement` (main issue)
3. Disables `NVreg_EnableGpuFirmware` (Optimus fix)
4. Enables `nvidia_drm modeset=1`
5. Sets `prime-select nvidia`
6. Configures Xorg for NVIDIA primary
7. Installs helper commands

## New Commands

```bash
nvidia-status           # Check GPU status
sudo nvidia-reload      # Reload driver (from TTY only)
```

## Files Modified

- `/etc/modprobe.d/nvidia-power-management.conf`
- `/etc/X11/xorg.conf.d/10-nvidia-primary.conf` (X11 only)
- `/etc/default/grub` (adds `nvidia-drm.modeset=1`)

**Backups:** Automatic in `/root/nvidia-580-fix-backups-[timestamp]/`

## Rollback

```bash
sudo rm /etc/modprobe.d/nvidia-power-management.conf
sudo rm /etc/X11/xorg.conf.d/10-nvidia-primary.conf
sudo cp /root/nvidia-580-fix-backups-*/grub /etc/default/grub
sudo prime-select on-demand
sudo update-grub && sudo update-initramfs -u && sudo reboot
```

## Verification

```bash
# After reboot
nvidia-status                                    # Should show: nvidia mode, DRM modeset: Y
cat /sys/module/nvidia_drm/parameters/modeset   # Should show: Y
prime-select query                               # Should show: nvidia

# Stability test (30+ minutes)
watch -n 1 nvidia-smi
# Open browser, play video, monitor Memory-Usage
```

## Troubleshooting

**Lock file exists:**
```bash
sudo rm /tmp/nvidia-fix-script.lock
```

**GRUB update failed:**
```bash
cat /tmp/grub-update.log
```

**Still crashing:**
```bash
sudo dmesg | grep nvidia
nvidia-status
```

## Technical Details

### Power Management Settings

| Parameter | Default | Fixed | Reason |
|-----------|---------|-------|--------|
| PreserveVideoMemoryAllocations | 1 | 0 | Memory conflicts |
| DynamicPowerManagement | 0x02 | 0x00 | Race conditions |
| EnableGpuFirmware | 1 | 0 | Optimus crashes |

### Error Signature

```
WARNING: CPU: 0 PID: xxxx at nvidia/nv.c:5081 nvidia_dev_put+0xb1/0xc0 [nvidia]
nvidia_close+0x1a2/0x270 [nvidia]
```

## Version History

**v1.1** (Current)
- Error handling with cleanup trap
- GRUB update verification
- X11 crash prevention in nvidia-reload
- Command validation
- Distribution check
- Lock file for concurrent execution
- /boot space check

**v1.0**
- Initial release

## Contributing

Feedback and improvements welcome. Test on your hardware and report results.

## License

MIT

## Disclaimer

Use at your own risk. Always backup important data.
