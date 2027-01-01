# Windows scripts

All for Windows PowerShell 5.1.

| Script | Does |
| --- | --- |
| `power-profile.ps1` | watts on battery, the twin of `scripts/linux/glymur-ssd/check-power.sh`: idle at the darkest and the brightest screen, and with all cores busy, about 4 minutes. With `-Connected` it measures a minute with everything plugged in and prints what the last sleeps cost and which devices reported errors. It changes only the screen's brightness, and puts it back |
| `fan-thermal-profile.ps1` | temperatures, CPU speed and power limits under load, the twin of `scripts/linux/fan-thermal-profile.sh` |
| `tpm-storage-evidence.ps1` | read-only: where the TPM keeps its state. Elevated |
| `make-fedora-card.ps1`, `prepare-fedora-card.ps1` | write the Fedora card ([steps](../linux/fedora/README.md)). **They erase the card or partition you name** |

The capture scripts of the first days are in [`evidence-tools`](https://github.com/linux-msm-omnibook5/omnibook5-evidence-tools).
