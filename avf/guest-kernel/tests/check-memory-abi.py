#!/usr/bin/env python3
"""Exercise the actual guest patch's transfer functions with SMCCC replies."""
from pathlib import Path
import subprocess
import sys
import tempfile

source = Path(sys.argv[1]).read_text()
state = source[source.index("static size_t pkvm_granule;"):
               source.index("static int __arm_smccc_do(")].replace("static bool pkvm_func_range;\n", "")
functions = source[source.index("static int __arm_smccc_do("):
                   source.index("static const struct arm64_mem_crypt_ops")]
preamble = r'''
#include <assert.h>
#include <errno.h>
#include <limits.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
typedef uint32_t u32;
typedef uint64_t phys_addr_t;
#define PAGE_SIZE 4096UL
#define IS_ALIGNED(value, alignment) (!((value) & ((alignment) - 1)))
#define SMCCC_RET_SUCCESS 0
#define ARM_SMCCC_VENDOR_HYP_KVM_MEM_SHARE_FUNC_ID 0xc6000003U
#define ARM_SMCCC_VENDOR_HYP_KVM_MEM_UNSHARE_FUNC_ID 0xc6000004U
#define READ_ONCE(value) (value)
#define WRITE_ONCE(value, next) ((value) = (next))
#define virt_to_phys(pointer) ((uintptr_t)(pointer))

struct arm_smccc_res {
    unsigned long a0;
    unsigned long a1;
};
struct exchange {
    u32 id;
    phys_addr_t address;
    unsigned long request;
    unsigned long status;
    unsigned long processed;
};
static const struct exchange *exchanges;
static size_t position;
static size_t total;

static void arm_smccc_1_1_invoke(u32 id, phys_addr_t address,
                              unsigned long request, unsigned long zero,
                              struct arm_smccc_res *result)
{
    assert(position < total);
    const struct exchange *step = &exchanges[position++];
    assert(id == step->id);
    assert(address == step->address);
    assert(request == step->request);
    assert(zero == 0);
    result->a0 = step->status;
    result->a1 = step->processed;
}
'''
tests = r'''
#define SHARE ARM_SMCCC_VENDOR_HYP_KVM_MEM_SHARE_FUNC_ID
#define UNSHARE ARM_SMCCC_VENDOR_HYP_KVM_MEM_UNSHARE_FUNC_ID
#define MMIO 0xc600000aU
#define IPA 0x80000000UL
#define ARRAY_SIZE(array) (sizeof(array) / sizeof((array)[0]))
#define SETUP(array, mode) setup(array, ARRAY_SIZE(array), mode)

static void setup(const struct exchange *array, size_t count, enum pkvm_mem_call_mode mode)
{
    exchanges = array;
    position = 0;
    total = count;
    pkvm_granule = PAGE_SIZE;
    pkvm_mem_mode = mode;
}

int main(void)
{
    const struct exchange genuine_range[] = {
        {SHARE, IPA, 1, 0, 1},
        {SHARE, IPA + PAGE_SIZE, 2, 0, 1},
        {SHARE, IPA + 2 * PAGE_SIZE, 1, 0, 1},
        {UNSHARE, IPA, 3, 0, 3},
    };
    SETUP(genuine_range, PKVM_MEM_PROBE_RANGE);
    assert(pkvm_set_memory_decrypted(IPA, 3) == 0);
    assert(pkvm_mem_mode == PKVM_MEM_RANGE);
    assert(pkvm_set_memory_encrypted(IPA, 3) == 0);
    assert(position == total);

    const struct exchange geniezone[] = {
        {SHARE, IPA, 1, 0, IPA},
        {SHARE, IPA + PAGE_SIZE, 0, 0, IPA + PAGE_SIZE},
        {UNSHARE, IPA, 0, 0, IPA},
        {UNSHARE, IPA + PAGE_SIZE, 0, 0, IPA + PAGE_SIZE},
        {MMIO, IPA, 2, 0, 2},
    };
    SETUP(geniezone, PKVM_MEM_PROBE_RANGE);
    assert(pkvm_set_memory_decrypted(IPA, 2) == 0);
    assert(pkvm_mem_mode == PKVM_MEM_LEGACY);
    assert(pkvm_set_memory_encrypted(IPA, 2) == 0);
    assert(arm_smccc_do_range(MMIO, IPA, 2, true) == 0);
    assert(position == total);

    const struct exchange explicit_legacy[] = {{SHARE, IPA, 0, 0, 0}};
    SETUP(explicit_legacy, PKVM_MEM_LEGACY);
    assert(pkvm_set_memory_decrypted(IPA, 1) == 0);
    assert(position == total);

    const struct exchange errors[] = {
        {SHARE, IPA, 1, 0, 0},
        {SHARE, IPA, 1, 0, 2},
        {SHARE, IPA, 1, (unsigned long)-1, IPA},
    };
    SETUP(errors, PKVM_MEM_PROBE_RANGE);
    assert(pkvm_set_memory_decrypted(IPA, 1) == -EPROTO);
    assert(pkvm_set_memory_decrypted(IPA, 1) == -EPROTO);
    assert(pkvm_set_memory_decrypted(IPA, 1) == -EPERM);
    assert(pkvm_mem_mode == PKVM_MEM_PROBE_RANGE);
    assert(pkvm_set_memory_decrypted(IPA, 0) == 0);
    assert(pkvm_set_memory_decrypted(IPA + 1, 1) == -EINVAL);
    assert(pkvm_set_memory_decrypted(IPA, -1) == -EINVAL);
    assert(position == total);

    const struct exchange bad_range[] = {{UNSHARE, IPA, 2, 0, 0}};
    SETUP(bad_range, PKVM_MEM_RANGE);
    assert(pkvm_set_memory_encrypted(IPA, 2) == -EPROTO);
    assert(position == total);
    puts("PASS: range negotiation, GenieZone legacy replies, MMIO independence and errors");
}
'''
with tempfile.TemporaryDirectory() as work:
    src = Path(work) / "check.c"
    binary = Path(work) / "check"
    src.write_text(preamble + state + functions + tests)
    subprocess.run(["cc", "-std=c11", "-Wall", "-Wextra", "-Werror",
                    "-fsanitize=undefined", str(src), "-o", str(binary)], check=True)
    subprocess.run([binary], check=True)
