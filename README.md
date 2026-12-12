# Xiaomi emerald / Evolution-X cnb

Device tree for an unofficial Evolution-X Android 17 port, using the HyperOS 3
OS3.0.308.0.WNFMIXM vendor snapshot.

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
