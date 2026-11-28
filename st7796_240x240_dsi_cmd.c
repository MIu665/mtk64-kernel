/*
 * ST7796 240x240 MIPI DSI CMD mode LCM driver
 *
 * Reverse-engineered from Onefive W1 (tinno_35g_b100) stock 32-bit kernel:
 *   LCM_DRIVER  @0xc9fc18
 *   get_params  @0xc039fb2c  -> 240x240, lcm_y=40, word_count=720,
 *                               vertical/horizontal_active=240, PLL_CLOCK=165
 *   init        @0xc039fc84  -> init table @0xc0ca7562 (26 entries, 0x42 bytes each)
 */
#ifndef BUILD_LK
#include <linux/string.h>
#endif

#include "lcm_drv.h"

#define REGFLAG_DELAY        0xFE
#define REGFLAG_END_OF_TABLE 0xFF

struct LCM_setting_table {
	unsigned cmd;
	unsigned char count;
	unsigned char para_list[64];
};

static LCM_UTIL_FUNCS lcm_util = { 0 };

#define MDELAY(n) (lcm_util.mdelay(n))

static struct LCM_setting_table lcm_initialization_setting[] = {
	{ 0xF0, 1, { 0xC3 } },
	{ 0xF0, 1, { 0x96 } },
	{ 0xEC, 3, { 0x00, 0x00, 0x01 } },
	{ 0xB4, 1, { 0x01 } },
	{ 0xB9, 2, { 0x02, 0xC0 } },
	{ 0x21, 0, { } },
	{ 0x3A, 1, { 0x77 } },
	{ 0xB1, 2, { 0x50, 0x10 } },
	{ 0xC1, 1, { 0x0F } },
	{ 0xC5, 1, { 0x1F } },
	{ 0xE8, 8, { 0x40, 0x8A, 0x1B, 0x1B, 0x10, 0x03, 0xB8, 0x33 } },
	{ 0x12, 0, { } },
	{ REGFLAG_DELAY, 120, { } },
	{ 0xE0, 14, { 0x70, 0x02, 0x05, 0x07, 0x05, 0x12, 0x21, 0x32,
		      0x38, 0x27, 0x13, 0x14, 0x25, 0x35 } },
	{ 0xE1, 14, { 0x70, 0x02, 0x06, 0x07, 0x06, 0x22, 0x23, 0x33,
		      0x39, 0x17, 0x13, 0x13, 0x24, 0x35 } },
	{ 0x36, 1, { 0x38 } },
	{ 0x35, 1, { 0x00 } },
	{ 0x2A, 4, { 0x00, 0x00, 0x00, 0xEF } },
	{ 0x2B, 4, { 0x00, 0x28, 0x01, 0x17 } },
	{ 0xF0, 1, { 0xC3 } },
	{ 0xF0, 1, { 0x69 } },
	{ 0x29, 0, { } },
	{ REGFLAG_DELAY, 50, { } },
	{ REGFLAG_END_OF_TABLE, 0x00, { } },
};

static void push_table(struct LCM_setting_table *table, unsigned int count,
		       unsigned char force_update)
{
	unsigned int i;

	for (i = 0; i < count; i++) {
		unsigned int cmd = table[i].cmd;

		switch (cmd) {
		case REGFLAG_DELAY:
			MDELAY(table[i].count);
			break;
		case REGFLAG_END_OF_TABLE:
			break;
		default:
			lcm_util.dsi_set_cmdq_V2(cmd, table[i].count, table[i].para_list,
					force_update);
		}
	}
}

static void lcm_set_util_funcs(const LCM_UTIL_FUNCS *util)
{
	memcpy(&lcm_util, util, sizeof(LCM_UTIL_FUNCS));
}

static void lcm_get_params(LCM_PARAMS *params)
{
	memset(params, 0, sizeof(LCM_PARAMS));

	params->type   = LCM_TYPE_DSI;
	params->width  = 240;
	params->height = 240;
	params->lcm_x  = 0;
	params->lcm_y  = 40;

	params->dsi.mode              = CMD_MODE;
	params->dsi.LANE_NUM          = LCM_ONE_LANE;
	params->dsi.data_format.color_order = LCM_COLOR_ORDER_RGB;
	params->dsi.data_format.trans_seq   = LCM_DSI_TRANS_SEQ_MSB_FIRST;
	params->dsi.data_format.padding     = LCM_DSI_PADDING_ON_LSB;
	params->dsi.data_format.format      = LCM_DSI_FORMAT_RGB888;
	params->dsi.PS                = LCM_PACKED_PS_24BIT_RGB888;
	params->dsi.word_count        = 720;

	params->dsi.vertical_active_line    = 240;
	params->dsi.horizontal_active_pixel = 240;
	params->dsi.PLL_CLOCK = 165;
	params->dsi.ssc_disable = 1;
}

static void lcm_init(void)
{
	MDELAY(10);
	push_table(lcm_initialization_setting,
		   sizeof(lcm_initialization_setting) / sizeof(struct LCM_setting_table),
		   1);
}

static void lcm_suspend(void)
{
	lcm_util.dsi_set_cmdq_V2(0x28, 0, NULL, 1);
	MDELAY(120);
	lcm_util.dsi_set_cmdq_V2(0x10, 0, NULL, 1);
}

static void lcm_resume(void)
{
	lcm_init();
}

static unsigned int lcm_compare_id(void)
{
	return 1;
}

LCM_DRIVER st7796_240x240_dsi_cmd_lcm_drv = {
	.name		= "st7796_240x240_dsi_cmd",
	.set_util_funcs = lcm_set_util_funcs,
	.get_params	= lcm_get_params,
	.init		= lcm_init,
	.suspend	= lcm_suspend,
	.resume		= lcm_resume,
	.compare_id	= lcm_compare_id,
};
