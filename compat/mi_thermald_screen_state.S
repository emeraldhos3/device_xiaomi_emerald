// SPDX-License-Identifier: Apache-2.0
// Audited HyperOS 308 screen-monitor ABI. Linked at VA 0xa6300.
// The worker's original device lookup, error path and epilogue are retained.
.text
.global emerald_screen_state_patch
emerald_screen_state_patch:
    mov w20, #-1
    adr x21, .property
    b .monitor
.property:
    .asciz "debug.tracing.screen_state"
.default:
    .asciz "0"
    .balign 4

// The original missing-device diagnostic occupies 0xa6360..0xa638b.
// The fixup does not write these bytes.
.org 0x8c
.monitor:
    mov x0, x21
    mov x1, sp
    adr x2, .default
    bl property_get_plt

    // Accept only the complete strings "1", "3" and "4" as screen-off.
    // Unknown, malformed and absent values use the screen-on restrictions.
    ldrh w8, [sp]
    cmp w8, #'1'
    b.eq .off
    cmp w8, #'3'
    b.eq .off
    cmp w8, #'4'
    cset w24, ne
    b .apply
.off:
    mov w24, wzr
.apply:
    cmp w24, w20
    b.eq .wait
    adrp x8, thermal_screen_state
    str w24, [x8, :lo12:thermal_screen_state]

    // Reuse the registered battery device callback under its existing mutex.
    add x0, x25, #0x48
    bl mutex_lock_plt
    ldur x8, [x25, #-0x30]
    mov x0, x19
    blr x8
    add x0, x25, #0x48
    bl mutex_unlock_plt

    // The original initial sample precedes SIC initialization.
    cmn w20, #1
    b.eq .remember
    bl update_sic
.remember:
    mov w20, w24
.wait:
    mov w0, #1
    bl sleep_plt
    b .monitor
.org 0x1e0
