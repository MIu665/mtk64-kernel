/* ST7796 240x240 MIPI DSI CMD mode LCM driver
 *
 * 逆向自 Onefive W1 (tinno_35g_b100) 原厂 32 位内核：
 *   LCM_DRIVER  @0xc9fc18
 *   get_params  @0xc039fb2c   -> width=240 height=240 lcm_y=40 PLL_CLOCK=165
 *   init        @0xc039fc84   -> 初始化表 @0xc0ca7562（26 条，每条 0x42 字节）
 *
 * 表格式：[DCS命令][参数个数][参数...]，0xFE=延时(ms)，0xFF=结束
 */
#include <linux/string.h>
#include <linux/delay.h>
#include "lcm_drv.h"

#define REGFLAG_DELAY   0xFE
#define REGFLAG_END     0xFF

static struct LCM_setting_table lcm_initialization_setting[] = {
    {0xFE, 0x00, {120}},
    {0x11, 0, {0x00}},
    {0xFE, 0x00, {120}},
    {0xF0, 1, {0xC3}},
    {0xF0, 1, {0x96}},
    {0xEC, 3, {0x00, 0x00, 0x01}},
    {0xB4, 1, {0x01}},
    {0xB9, 2, {0x02, 0xC0}},
    {0x21, 0, {0x00}},
    {0x3A, 1, {0x77}},
    {0xB1, 2, {0x50, 0x10}},
    {0xC1, 1, {0x0F}},
    {0xC5, 1, {0x1F}},
    {0xE8, 8, {0x40, 0x8A, 0x1B, 0x1B, 0x10, 0x03, 0xB8, 0x33}},
    {0x12, 0, {0x00}},
    {0xE0, 14, {0x70, 0x02, 0x05, 0x07, 0x05, 0x12, 0x21, 0x32, 0x38, 0x27, 0x13, 0x14, 0x25, 0x35}},
    {0xE1, 14, {0x70, 0x02, 0x06, 0x07, 0x06, 0x22, 0x23, 0x33, 0x39, 0x17, 0x13, 0x13, 0x24, 0x35}},
    {0x36, 1, {0x38}},
    {0x35, 1, {0x00}},
    {0x2A, 4, {0x00, 0x00, 0x00, 0xEF}},
    {0x2B, 4, {0x00, 0x28, 0x01, 0x17}},
    {0xF0, 1, {0xC3}},
    {0xF0, 1, {0x69}},
    {0x29, 0, {0x00}},
    {0xFE, 0x00, {50}},
    {0xFF, 0x00, {0x00}},
};

static void push_table(struct LCM_setting_table *table, unsigned int count,
                       unsigned char force_update)
{
    unsigned int i;

    for (i = 0; i < count; i++) {
        unsigned int cmd = table[i].cmd;

        if (cmd == REGFLAG_DELAY) {
            if (table[i].para_list[0] >= 20)
                LCM_UTIL_MDELAY(table[i].para_list[0]);
            else
                LCM_UTIL_MDELAY(1);
            continue;
        }
        if (cmd == REGFLAG_END)
            break;
        dsi_set_cmdq_V2((unsigned char)cmd, table[i].count, table[i].para_list,
                        force_update);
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
    LCM_UTIL_MDELAY(10);
    push_table(lcm_initialization_setting,
               sizeof(lcm_initialization_setting) / sizeof(struct LCM_setting_table),
               1);
}

static void lcm_suspend(void)
{
    dsi_set_cmdq_V2(0x28, 0, NULL, 1);
    LCM_UTIL_MDELAY(120);
    dsi_set_cmdq_V2(0x10, 0, NULL, 1);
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
    .name = "st7796_240x240_dsi_cmd",
    .set_util_funcs = lcm_set_util_funcs,
    .get_params = lcm_get_params,
    .init = lcm_init,
    .suspend = lcm_suspend,
    .resume = lcm_resume,
    .compare_id = lcm_compare_id,
};
