# Emerald AVF and Linux Terminal

Terminal starts Debian with `match_host`. During vendor extraction,
`../compat/blob-fixups.json` updates the eight CPU online-node modes in
`vendor.mediatek.hardware.mtkpower@1.0-init.rc` from `0660` to `0664`.
This permits crosvm to read the CPU status while preserving the original
`system:system` ownership and write permissions. The stock crosvm implementation
can then discover the complete host topology.

The guest compatibility patch targets Android Common Kernel commit
`3a7d1771d492` from the Debian image with guest kernel
`6.12.93-android16-6-g3a7d1771d492-ab16496487-4k`. Apply it to the
**Debian guest kernel source** with
`bash device/xiaomi/emerald/avf/guest-kernel/apply.sh /path/to/guest/common`.

The affected GenieZone firmware advertises range support in `HYP_MEMINFO`.
For range `MEM_SHARE` and `MEM_UNSHARE`, it reports success with the input
physical address still in the register that should contain a granule count.
The Debian kernel then loops during `dma_atomic_pool_init`.

The patch negotiates the memory ABI with a one-granule request. A valid range
response preserves range operations, and a legacy address echo selects the
single-granule calls. The kernel checks the return status and rejects invalid
range counts. MMIO guard selection is independent of the memory ABI.

Build the arm64 guest kernel and its matching `initramfs.img` together.
The separate guest-image packaging patch
`guest-kernel/ferrochrome-local-kernel.patch` can be applied to the
Ferrochrome build checkout of packages/modules/Virtualization. Run its Debian image builder with
`build/debian/build.sh -a aarch64 -K /path/to/guest/dist` to package both
artifacts from that directory. The regular CI kernel selection remains the
default when `-K` is absent.

The ROM's host kernel and the Debian guest kernel are separate build inputs.
Terminal installs the resulting Ferrochrome image through its image delivery
mechanism. The ROM build alone does not replace Google's downloaded guest
kernel.

On Emerald, a temporary copy of the exact Debian kernel using single-granule
memory calls allocated both DMA pools, brought up eight vCPUs and reached
Terminal's interactive shell. The source compatibility patch was also checked
with native tests for range, legacy, malformed and error responses. Run the
same checks on the build host with:

```sh
python3 device/xiaomi/emerald/avf/guest-kernel/tests/check-memory-abi.py \
  /path/to/guest/common/drivers/virt/coco/pkvm-guest/arm-pkvm-guest.c
```
