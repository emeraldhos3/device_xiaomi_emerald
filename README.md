# Xiaomi emerald / Evolution-X cnb

Device tree for an unofficial Evolution-X Android 17 port, using the HyperOS 4
OS4.0.1.0.XFOMIXM vendor snapshot (`hyperos-4.0.1`, with non-`n6r` camera tuning
preserved from `OS3.0.308.0.WNFMIXM`) and ACK `android16-6` GKI (`6.12.69`).

- [Server source setup and build instructions](EVOX-CNB.md)
- [Combined local manifest](manifests/emerald-cnb.xml)
- [Integration status and TODO](TODO-EVOX.md)
- [Maintainer extraction workflow](EXTRACTION.md)

Authorized builders use the private `emeraldhos3/vendor_xiaomi_emerald` snapshot at
`vendor/xiaomi/emerald`; no stock download is required on the build server.
Kernel prebuilts are a separate project. The upstream fork relationship is retained.

This branch has static integration changes only. A complete EvoX build, boot and
hardware operation have not yet been verified. Local PC compilation is not part of
this workflow; first build and further diagnostics belong on the build server.
