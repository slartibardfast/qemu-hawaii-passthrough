/*
 * The AMD CIK reset decision table, without a card (plan/0010#reset-instruments).
 *
 * The quirk calls vfio_radeon_reset_action() and vfio_radeon_smc_running(); this test pins both, so
 * a rebase or a "tidy" cannot change what a separation boot means.
 *
 * SPDX-License-Identifier: GPL-2.0-or-later
 */
#include "hw/vfio/vfio-radeon-reset.h"

#include <assert.h>
#include <stdio.h>

static void put_le32(uint8_t *p, uint32_t value)
{
    p[0] = value;
    p[1] = value >> 8;
    p[2] = value >> 16;
    p[3] = value >> 24;
}

/*
 * The SMC image parse: the header's byte fields, the RAM bounds, and the refusals that keep a wrong
 * file from being written into the card (plan/0011#reset-the-card-with-the-smc-running).
 */
static void test_smc_image(void)
{
    uint8_t buf[0x1100] = { 0 };
    struct vfio_radeon_smc_image image = { 0 };

    put_le32(buf + 20, 0x1000);  /* ucode_size_bytes */
    put_le32(buf + 24, 0x20);    /* ucode_array_offset_bytes */
    put_le32(buf + 32, 0x20000); /* ucode_start_addr */
    assert(vfio_radeon_smc_image_parse(buf, sizeof(buf), &image));
    assert(image.start == 0x20000 && image.size == 0x1000 && image.offset == 0x20);

    assert(!vfio_radeon_smc_image_parse(buf, 35, &image));
    put_le32(buf + 20, 0x1002);
    assert(!vfio_radeon_smc_image_parse(buf, sizeof(buf), &image));
    put_le32(buf + 20, 0x1000);
    put_le32(buf + 24, 0x2000);
    assert(!vfio_radeon_smc_image_parse(buf, sizeof(buf), &image));
    put_le32(buf + 24, 0x20);
    put_le32(buf + 32, 0x40000);
    assert(!vfio_radeon_smc_image_parse(buf, sizeof(buf), &image));
    put_le32(buf + 32, 0x3F800);
    assert(!vfio_radeon_smc_image_parse(buf, sizeof(buf), &image));
}

int main(void)
{
    /* ci_smc.c:ci_is_smc_running(): clock gate bit 0 clear and the PC past the boot ROM. */
    assert(vfio_radeon_smc_running(0xfffffffe, 0x20100));
    assert(!vfio_radeon_smc_running(0xffffffff, 0x20100));
    assert(!vfio_radeon_smc_running(0xfffffffe, 0x200ff));

    /* A working kernel reset wins over everything, forced or not. */
    assert(vfio_radeon_reset_action(true, true, true) == VFIO_RADEON_RESET_DEFER);
    assert(vfio_radeon_reset_action(true, false, false) == VFIO_RADEON_RESET_DEFER);

    /* The SMC stopped: the config reset cannot complete unless the experiment forces it. */
    assert(vfio_radeon_reset_action(false, false, false) == VFIO_RADEON_RESET_NO_SMC);
    assert(vfio_radeon_reset_action(false, false, true) == VFIO_RADEON_RESET_CONFIG);

    /* The SMC running: the config reset runs. */
    assert(vfio_radeon_reset_action(false, true, false) == VFIO_RADEON_RESET_CONFIG);

    test_smc_image();

    puts("ok: the AMD CIK reset decision table and the SMC image parse");
    return 0;
}
