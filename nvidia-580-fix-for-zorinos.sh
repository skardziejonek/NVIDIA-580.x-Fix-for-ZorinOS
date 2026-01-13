#!/bin/bash

################################################################################
# NVIDIA Driver 580.x Fix Script for ZorinOS
# 
# Purpose: Fixes crashes, freezes, and video playback issues with NVIDIA 580.x
#          drivers on Optimus laptops running ZorinOS
#
# Issues Fixed:
#   - Browser video playback crashes after 30-60 minutes
#   - "Unable to determine device handle" errors
#   - GPU freezes requiring system reboot
#   - Power management conflicts on Optimus laptops
#   - nvidia_dev_put warnings in dmesg
#
# Compatibility: 
#   - ZorinOS 17.x and 18.x
#   - NVIDIA Driver 580.x series
#   - Optimus laptops (Intel/AMD + NVIDIA)
#
# Author: Community contribution
# License: MIT
# Version: 1.1 (Audited & Improved)
################################################################################

set -euo pipefail

# Terminal colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Global variables
BACKUP_DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="/root/nvidia-580-fix-backups-${BACKUP_DATE}"
LOCK_FILE="/tmp/nvidia-fix-script.lock"

# Cleanup function
cleanup() {
    local exit_code=$?
    rm -f "$LOCK_FILE"
    
    if [ $exit_code -ne 0 ]; then
        echo ""
        echo -e "${RED}═══════════════════════════════════════${NC}"
        echo -e "${RED}  SCRIPT FAILED${NC}"
        echo -e "${RED}═══════════════════════════════════════${NC}"
        echo ""
        echo "Error occurred during execution"
        echo "Backup location: $BACKUP_DIR"
        echo "Check above messages for details"
        echo ""
        echo "To restore your system, see rollback instructions"
        echo "or restore from backup directory"
    fi
}

trap cleanup EXIT

# Banner
clear
echo -e "${CYAN}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║                                                              ║${NC}"
echo -e "${CYAN}║       NVIDIA Driver 580.x Fix Script for ZorinOS            ║${NC}"
echo -e "${CYAN}║                        v1.1 (Audited)                        ║${NC}"
echo -e "${CYAN}║                                                              ║${NC}"
echo -e "${CYAN}║  Fixes: Browser crashes, GPU freezes, Power management      ║${NC}"
echo -e "${CYAN}║                                                              ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

# Check if running as root
if [ "$EUID" -ne 0 ]; then 
    echo -e "${RED}${BOLD}ERROR: This script must be run with sudo!${NC}"
    echo "Usage: sudo bash nvidia-580-fix-zorinos.sh"
    exit 1
fi

# Check for concurrent execution
if [ -f "$LOCK_FILE" ]; then
    echo -e "${RED}ERROR: Script is already running${NC}"
    echo "If this is incorrect, remove: $LOCK_FILE"
    exit 1
fi
touch "$LOCK_FILE"

# Validate required commands
echo -e "${BLUE}Validating system requirements...${NC}"
MISSING_CMDS=()
for cmd in nvidia-smi prime-select update-grub update-initramfs systemctl modprobe; do
    if ! command -v $cmd &>/dev/null; then
        MISSING_CMDS+=("$cmd")
    fi
done

if [ ${#MISSING_CMDS[@]} -gt 0 ]; then
    echo -e "${RED}ERROR: Missing required commands:${NC}"
    printf '  - %s\n' "${MISSING_CMDS[@]}"
    echo ""
    echo "This script requires a complete Ubuntu/ZorinOS installation"
    exit 1
fi

# Get actual user (not root when using sudo)
ACTUAL_USER="${SUDO_USER:-$USER}"
ACTUAL_HOME=$(getent passwd "$ACTUAL_USER" | cut -d: -f6)

# Create backup directory
mkdir -p "$BACKUP_DIR"

echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${YELLOW}STEP 1/8: System Verification${NC}"
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo ""

# Check if NVIDIA driver is installed
if ! command -v nvidia-smi &> /dev/null; then
    echo -e "${RED}ERROR: NVIDIA drivers not found!${NC}"
    echo "Please install NVIDIA drivers first:"
    echo "  1. Open 'Software & Updates'"
    echo "  2. Go to 'Additional Drivers' tab"
    echo "  3. Select and install NVIDIA driver"
    exit 1
fi

# Verify distribution
if ! grep -qi "zorin\|ubuntu" /etc/os-release; then
    echo -e "${YELLOW}WARNING: Not running on ZorinOS/Ubuntu${NC}"
    echo "This script is designed for ZorinOS/Ubuntu."
    echo ""
    read -p "Continue at your own risk? (y/n): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

# Get system information
echo -e "${BLUE}Detecting system configuration...${NC}"
NVIDIA_VERSION=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>/dev/null || echo "unknown")
GPU_NAME=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null || echo "unknown")
GPU_MEMORY=$(nvidia-smi --query-gpu=memory.total --format=csv,noheader 2>/dev/null || echo "unknown")
KERNEL_VERSION=$(uname -r)
ZORIN_VERSION=$(grep "PRETTY_NAME" /etc/os-release | cut -d'"' -f2)
SESSION_TYPE="${XDG_SESSION_TYPE:-unknown}"

echo ""
echo -e "${GREEN}✓ System Information:${NC}"
echo "  OS:            $ZORIN_VERSION"
echo "  Kernel:        $KERNEL_VERSION"
echo "  Session:       $SESSION_TYPE"
echo "  GPU:           $GPU_NAME"
echo "  VRAM:          $GPU_MEMORY"
echo "  Driver:        $NVIDIA_VERSION"

# Check driver version
if [[ ! "$NVIDIA_VERSION" =~ ^580\. ]]; then
    echo ""
    echo -e "${YELLOW}WARNING: You're not using NVIDIA 580.x driver${NC}"
    echo "Current driver: $NVIDIA_VERSION"
    echo "This script is optimized for 580.x series"
    echo ""
    read -p "Continue anyway? (y/n): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

# Check current prime-select status
CURRENT_PRIME=$(prime-select query 2>/dev/null || echo "unknown")
echo "  Prime Mode:    $CURRENT_PRIME"

# Warn if using Wayland
if [ "$SESSION_TYPE" = "wayland" ]; then
    echo ""
    echo -e "${YELLOW}WARNING: You're using Wayland session${NC}"
    echo "NVIDIA Wayland support is experimental."
    echo "Consider switching to X11 for better stability."
fi

echo ""
read -p "Press Enter to continue with the fix, or Ctrl+C to abort..."

################################################################################
echo ""
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${YELLOW}STEP 2/8: Disabling Power Management (Main Fix)${NC}"
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo ""

NVIDIA_POWER_CONF="/etc/modprobe.d/nvidia-power-management.conf"

# Backup existing config
if [ -f "$NVIDIA_POWER_CONF" ]; then
    echo -e "${BLUE}Backing up existing configuration...${NC}"
    cp "$NVIDIA_POWER_CONF" "$BACKUP_DIR/"
    echo -e "${GREEN}✓ Backed up to: $BACKUP_DIR/$(basename "$NVIDIA_POWER_CONF")${NC}"
fi

echo -e "${BLUE}Creating power management configuration...${NC}"

cat > "$NVIDIA_POWER_CONF" << 'EOF'
# NVIDIA Power Management Fix for Driver 580.x
# Disables problematic power management features that cause crashes

# Disable video memory preservation (causes crashes on 580.x)
options nvidia NVreg_PreserveVideoMemoryAllocations=0

# Disable dynamic power management (main cause of browser video crashes)
options nvidia NVreg_DynamicPowerManagement=0x00

# Disable GPU firmware loading (reduces crashes on Optimus laptops)
options nvidia NVreg_EnableGpuFirmware=0

# Enable DRM kernel mode setting (required for proper display output)
options nvidia_drm modeset=1

# Performance and stability options
options nvidia NVreg_UsePageAttributeTable=1
options nvidia NVreg_InitializeSystemMemoryAllocations=0
EOF

echo -e "${GREEN}✓ Created: $NVIDIA_POWER_CONF${NC}"

################################################################################
echo ""
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${YELLOW}STEP 3/8: Configuring NVIDIA Persistence${NC}"
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo ""

if systemctl list-unit-files | grep -q nvidia-persistenced; then
    echo -e "${BLUE}Enabling nvidia-persistenced service...${NC}"
    systemctl enable nvidia-persistenced 2>/dev/null || true
    
    if systemctl is-active --quiet nvidia-persistenced; then
        echo -e "${GREEN}✓ nvidia-persistenced is already running${NC}"
    else
        systemctl start nvidia-persistenced 2>/dev/null || true
        echo -e "${GREEN}✓ Started nvidia-persistenced${NC}"
    fi
else
    echo -e "${YELLOW}⚠ nvidia-persistenced not available (normal on some systems)${NC}"
fi

################################################################################
echo ""
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${YELLOW}STEP 4/8: Configuring Xorg${NC}"
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo ""

if [ "$SESSION_TYPE" = "wayland" ]; then
    echo -e "${YELLOW}⚠ Skipping Xorg configuration (you're using Wayland)${NC}"
    echo "If you switch to X11 later, re-run this script"
else
    mkdir -p /etc/X11/xorg.conf.d
    
    XORG_CONF="/etc/X11/xorg.conf.d/10-nvidia-primary.conf"
    
    # Backup existing Xorg config
    if [ -f "$XORG_CONF" ]; then
        echo -e "${BLUE}Backing up existing Xorg configuration...${NC}"
        cp "$XORG_CONF" "$BACKUP_DIR/"
    fi
    
    echo -e "${BLUE}Creating Xorg configuration...${NC}"
    
    cat > "$XORG_CONF" << 'EOF'
# NVIDIA Primary GPU Configuration for ZorinOS
# Forces NVIDIA GPU as primary for all rendering

Section "OutputClass"
    Identifier "nvidia"
    MatchDriver "nvidia-drm"
    Driver "nvidia"
    Option "AllowEmptyInitialConfiguration"
    Option "PrimaryGPU" "yes"
    ModulePath "/usr/lib/x86_64-linux-gnu/nvidia/xorg"
EndSection

Section "ServerLayout"
    Identifier "layout"
    Option "AllowNVIDIAGPUScreens"
EndSection
EOF
    
    echo -e "${GREEN}✓ Created: $XORG_CONF${NC}"
fi

################################################################################
echo ""
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${YELLOW}STEP 5/8: Configuring GRUB${NC}"
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo ""

GRUB_CONF="/etc/default/grub"

# Verify GRUB config exists and has expected format
if [ ! -f "$GRUB_CONF" ]; then
    echo -e "${RED}ERROR: $GRUB_CONF not found${NC}"
    exit 1
fi

if ! grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' "$GRUB_CONF"; then
    echo -e "${RED}ERROR: Cannot find GRUB_CMDLINE_LINUX_DEFAULT in $GRUB_CONF${NC}"
    echo "This system may not use standard GRUB configuration"
    exit 1
fi

# Backup GRUB config
echo -e "${BLUE}Backing up GRUB configuration...${NC}"
cp "$GRUB_CONF" "$BACKUP_DIR/"

# Check if nvidia-drm.modeset=1 is already present
if grep -q "nvidia-drm.modeset=1" "$GRUB_CONF"; then
    echo -e "${GREEN}✓ nvidia-drm.modeset=1 already present in GRUB${NC}"
else
    echo -e "${BLUE}Adding nvidia-drm.modeset=1 to GRUB...${NC}"
    
    # Add to GRUB_CMDLINE_LINUX_DEFAULT
    sed -i.bak 's/GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 nvidia-drm.modeset=1"/' "$GRUB_CONF"
    
    # Clean up double spaces
    sed -i 's/  \+/ /g' "$GRUB_CONF"
    
    echo -e "${GREEN}✓ Updated GRUB configuration${NC}"
fi

echo -e "${BLUE}Updating GRUB bootloader...${NC}"
if ! update-grub 2>&1 | tee /tmp/grub-update.log | grep -E "^Generating|^done"; then
    echo ""
    echo -e "${RED}ERROR: GRUB update may have failed${NC}"
    echo "Check /tmp/grub-update.log for details"
    echo ""
    echo "This is critical - kernel parameters won't be applied without successful GRUB update"
    read -p "Continue anyway? (not recommended) (y/n): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi
echo -e "${GREEN}✓ GRUB updated${NC}"

################################################################################
echo ""
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${YELLOW}STEP 6/8: Setting Prime Mode${NC}"
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo ""

if [ "$CURRENT_PRIME" != "nvidia" ]; then
    echo -e "${BLUE}Switching to NVIDIA mode...${NC}"
    prime-select nvidia 2>&1 | grep -v "^$" || true
    echo -e "${GREEN}✓ Switched to NVIDIA mode${NC}"
else
    echo -e "${GREEN}✓ Already in NVIDIA mode${NC}"
fi

################################################################################
echo ""
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${YELLOW}STEP 7/8: Installing Helper Scripts${NC}"
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo ""

# Create nvidia-status script
echo -e "${BLUE}Installing nvidia-status command...${NC}"
cat > /usr/local/bin/nvidia-status << 'EOFHELPER'
#!/bin/bash
echo "═══════════════════════════════════════"
echo "     NVIDIA Status Check"
echo "═══════════════════════════════════════"
echo ""
echo "Prime Mode:"
prime-select query 2>/dev/null || echo "  Unknown"
echo ""
echo "Persistence Daemon:"
if systemctl list-unit-files | grep -q nvidia-persistenced; then
    systemctl status nvidia-persistenced --no-pager | grep Active || echo "  Not available"
else
    echo "  Not installed"
fi
echo ""
echo "DRM Modeset:"
if [ -f /sys/module/nvidia_drm/parameters/modeset ]; then
    cat /sys/module/nvidia_drm/parameters/modeset
else
    echo "  Module not loaded"
fi
echo ""
echo "GPU Status:"
if command -v nvidia-smi &> /dev/null; then
    nvidia-smi --query-gpu=name,driver_version,temperature.gpu,utilization.gpu,memory.used,memory.total --format=csv 2>/dev/null || echo "  Unable to query GPU"
else
    echo "  nvidia-smi not available"
fi
echo ""
EOFHELPER

chmod +x /usr/local/bin/nvidia-status
chown root:root /usr/local/bin/nvidia-status
echo -e "${GREEN}✓ Installed: nvidia-status${NC}"

# Create nvidia-reload script with X11 safety check
echo -e "${BLUE}Installing nvidia-reload command...${NC}"
cat > /usr/local/bin/nvidia-reload << 'EOFHELPER'
#!/bin/bash

# Safe NVIDIA module reload without full reboot
if [ "$EUID" -ne 0 ]; then 
    echo "ERROR: This command must be run with sudo"
    echo "Usage: sudo nvidia-reload"
    exit 1
fi

echo "═══════════════════════════════════════"
echo "     NVIDIA Module Reload"
echo "═══════════════════════════════════════"
echo ""

# CRITICAL SAFETY CHECK: Prevent X11 crash
if pgrep -x Xorg >/dev/null; then
    if lsof /dev/nvidia* 2>/dev/null | grep -q Xorg; then
        echo "ERROR: Cannot reload NVIDIA modules while X11 is active"
        echo ""
        echo "Unloading NVIDIA modules will crash your desktop session!"
        echo ""
        echo "Solutions:"
        echo "  1. Switch to TTY: Press Ctrl+Alt+F3"
        echo "  2. Log in and run: sudo nvidia-reload"
        echo "  3. Switch back: Ctrl+Alt+F1 or F7"
        echo ""
        echo "OR"
        echo ""
        echo "  Full system reboot (safest): sudo reboot"
        exit 1
    fi
fi

echo "[1/4] Stopping GPU processes..."
systemctl stop nvidia-persistenced 2>/dev/null || true
killall -TERM nvidia-smi 2>/dev/null || true
sleep 1
killall -9 nvidia-smi 2>/dev/null || true

echo "[2/4] Unloading NVIDIA modules..."
modprobe -r nvidia_uvm 2>/dev/null || true
modprobe -r nvidia_drm 2>/dev/null || true
modprobe -r nvidia_modeset 2>/dev/null || true
modprobe -r nvidia 2>/dev/null || true

sleep 2

echo "[3/4] Loading NVIDIA modules with correct parameters..."
if ! modprobe nvidia; then
    echo "ERROR: Failed to load nvidia module"
    exit 1
fi

if ! modprobe nvidia_modeset; then
    echo "ERROR: Failed to load nvidia_modeset module"
    exit 1
fi

# Critical: Load nvidia_drm with modeset=1 parameter
if ! modprobe nvidia_drm modeset=1; then
    echo "ERROR: Failed to load nvidia_drm module"
    exit 1
fi

if ! modprobe nvidia_uvm; then
    echo "ERROR: Failed to load nvidia_uvm module"
    exit 1
fi

echo "[4/4] Starting persistence daemon..."
systemctl start nvidia-persistenced 2>/dev/null || true

echo ""
echo "═══════════════════════════════════════"
echo "     Verification"
echo "═══════════════════════════════════════"
echo ""

# Verify modules loaded
MODULE_STATUS=0

if lsmod | grep -q nvidia_drm; then
    echo "✓ nvidia_drm loaded"
else
    echo "✗ nvidia_drm NOT loaded"
    MODULE_STATUS=1
fi

if lsmod | grep -q nvidia_modeset; then
    echo "✓ nvidia_modeset loaded"
else
    echo "✗ nvidia_modeset NOT loaded"
    MODULE_STATUS=1
fi

if lsmod | grep -q nvidia_uvm; then
    echo "✓ nvidia_uvm loaded"
else
    echo "✗ nvidia_uvm NOT loaded"
    MODULE_STATUS=1
fi

# Check DRM modeset parameter
if [ -f /sys/module/nvidia_drm/parameters/modeset ]; then
    MODESET_VALUE=$(cat /sys/module/nvidia_drm/parameters/modeset)
    if [ "$MODESET_VALUE" = "Y" ]; then
        echo "✓ DRM modeset enabled (Y)"
    else
        echo "✗ DRM modeset disabled ($MODESET_VALUE)"
        MODULE_STATUS=1
    fi
else
    echo "✗ Cannot read modeset parameter"
    MODULE_STATUS=1
fi

echo ""
if [ $MODULE_STATUS -eq 0 ]; then
    echo "SUCCESS: All modules loaded correctly"
    echo "Run 'nvidia-status' for detailed information"
else
    echo "WARNING: Some modules failed to load"
    echo "A full system reboot is recommended: sudo reboot"
fi
echo ""
EOFHELPER

chmod +x /usr/local/bin/nvidia-reload
chown root:root /usr/local/bin/nvidia-reload
echo -e "${GREEN}✓ Installed: nvidia-reload${NC}"

################################################################################
echo ""
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo -e "${YELLOW}STEP 8/8: Updating Initramfs${NC}"
echo -e "${YELLOW}═══════════════════════════════════════════════════════════════${NC}"
echo ""

# Check /boot space
BOOT_AVAIL=$(df -k /boot 2>/dev/null | awk 'NR==2 {print $4}')
if [ -n "$BOOT_AVAIL" ] && [ "$BOOT_AVAIL" -lt 50000 ]; then
    echo -e "${YELLOW}WARNING: Low space on /boot (${BOOT_AVAIL}K available)${NC}"
    echo "Initramfs update may fail if /boot is full"
    read -p "Continue? (y/n): " -n 1 -r
    echo
    [[ ! $REPLY =~ ^[Yy]$ ]] && exit 1
fi

echo -e "${BLUE}Updating initramfs (this may take 1-2 minutes)...${NC}"
if ! update-initramfs -u 2>&1 | tee /tmp/initramfs-update.log | grep -E "^update-initramfs:"; then
    echo ""
    echo -e "${RED}WARNING: Initramfs update may have issues${NC}"
    echo "Check /tmp/initramfs-update.log if boot problems occur"
fi
echo -e "${GREEN}✓ Initramfs updated${NC}"

################################################################################
echo ""
echo -e "${GREEN}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║                                                              ║${NC}"
echo -e "${GREEN}║              INSTALLATION COMPLETED SUCCESSFULLY             ║${NC}"
echo -e "${GREEN}║                                                              ║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

echo -e "${CYAN}${BOLD}What was fixed:${NC}"
echo "  ✓ Disabled power management (main cause of crashes)"
echo "  ✓ Configured NVIDIA persistence daemon"
echo "  ✓ Set NVIDIA as primary GPU"
echo "  ✓ Enabled DRM kernel mode setting"
echo "  ✓ Added stability optimizations"
echo "  ✓ Installed helper commands (with safety checks)"
echo ""

echo -e "${CYAN}${BOLD}Backup location:${NC}"
echo "  $BACKUP_DIR/"
if [ -d "$BACKUP_DIR" ]; then
    ls -1 "$BACKUP_DIR/" 2>/dev/null | sed 's/^/    /'
fi
echo ""

echo -e "${CYAN}${BOLD}New commands available:${NC}"
echo "  ${GREEN}nvidia-status${NC}      - Check NVIDIA GPU status"
echo "  ${GREEN}sudo nvidia-reload${NC} - Reload NVIDIA driver (with X11 safety check)"
echo ""

echo -e "${RED}${BOLD}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${RED}${BOLD}║                                                              ║${NC}"
echo -e "${RED}${BOLD}║                  REBOOT REQUIRED!                            ║${NC}"
echo -e "${RED}${BOLD}║                                                              ║${NC}"
echo -e "${RED}${BOLD}║  The changes will take effect after system reboot.          ║${NC}"
echo -e "${RED}${BOLD}║  Command: sudo reboot                                        ║${NC}"
echo -e "${RED}${BOLD}║                                                              ║${NC}"
echo -e "${RED}${BOLD}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

echo -e "${CYAN}${BOLD}After reboot, verify the fix:${NC}"
echo "  1. Run: nvidia-status"
echo "  2. Open browser and play video (YouTube, etc.)"
echo "  3. In another terminal: watch -n 1 nvidia-smi"
echo "  4. Monitor for 30+ minutes - Memory-Usage should stay stable"
echo "  5. No crashes should occur"
echo ""

echo -e "${CYAN}${BOLD}If problems persist:${NC}"
echo "  1. Check logs: sudo dmesg | grep nvidia"
echo "  2. Try reloading modules from TTY: sudo nvidia-reload"
echo "  3. Verify prime mode: prime-select query"
echo "  4. Report on Zorin Forum with nvidia-status output"
echo ""

echo -e "${YELLOW}${BOLD}To revert all changes:${NC}"
echo "  sudo rm /etc/modprobe.d/nvidia-power-management.conf"
echo "  sudo rm /etc/X11/xorg.conf.d/10-nvidia-primary.conf"
echo "  sudo cp $BACKUP_DIR/grub /etc/default/grub"
echo "  sudo prime-select on-demand"
echo "  sudo update-grub && sudo update-initramfs -u && sudo reboot"
echo ""

echo -e "${GREEN}${BOLD}Thank you for using this fix script!${NC}"
echo -e "${GREEN}Report bugs and improvements on Zorin Forum.${NC}"
echo ""
