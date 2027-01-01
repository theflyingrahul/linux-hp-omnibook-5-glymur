# Read-only TPM look

`glymur_tpm_read.c` asks the secure app `qcom.tz.tpm`, the firmware TPM that
BitLocker uses, five fixed questions: `TPM2_GetCapability` four times and
`TPM2_PCR_Read` once. No other command can be passed in, and it registers no
TPM device. Everything runs at load time, and the module never stays loaded:
`insmod` reports "Operation canceled" when all went well.

Run it only through `scripts/linux/glymur-ssd/check-tpm-read.sh`, which asks
first and goes one stage at a time (`stage=1` lookup, `2` version and window
address, `3` window header, `4` the commands). It stops when:

- the window's address is not the one in the ACPI TPM2 table;
- Linux uses that memory itself, or its layout is not what Windows expects;
- a message or a TPM command fails.

After a failed message it keeps its buffers, because the app may still hold
them. Restart then.

Message format and background: `notes/docs/tpm-2026-12-24.md`. Build and sign it as
`scripts/linux/glymur-hwkey/README.md` describes.
