#ifndef _AML_MEDIA_COMPAT_H
#define _AML_MEDIA_COMPAT_H
#include <linux/types.h>
#include <linux/amlogic/media/frame_sync/ptsserv.h>
static inline int aml_pts_lookup_offset_us64_compat(u8 type, u32 offset,
		u32 *val, u32 pts_margin, u64 *uS64)
{
	u32 frame_size = 0;
	return pts_lookup_offset_us64(type, offset, val, &frame_size,
			pts_margin, uS64);
}
static inline int aml_pts_lookup_offset_compat(u8 type, u32 offset,
		u32 *val, u32 pts_margin)
{
	u32 frame_size = 0;
	return pts_lookup_offset(type, offset, val, &frame_size, pts_margin);
}
static inline int aml_pts_lookup_compat(u8 type, u32 *val, u32 pts_margin)
{
	u32 frame_size = 0;
	return pts_lookup(type, val, &frame_size, pts_margin);
}
#define pts_lookup(...) aml_pts_lookup_compat(__VA_ARGS__)
#define pts_lookup_offset_us64(...) aml_pts_lookup_offset_us64_compat(__VA_ARGS__)
#define pts_lookup_offset(...) aml_pts_lookup_offset_compat(__VA_ARGS__)
#endif
