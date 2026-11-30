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

    puts("ok: the AMD CIK reset decision table");
    return 0;
}
