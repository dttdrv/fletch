#pragma once
#include <ApplicationServices/ApplicationServices.h>
#include <stdbool.h>

// private WindowServer and HIServices cursor calls. there is no public equivalent.

typedef int CGSConnectionID;

extern CGSConnectionID CGSMainConnectionID(void);

// images holds one CGImage per scale. frames are stacked top to bottom in each image.
extern CGError CGSRegisterCursorWithImages(CGSConnectionID cid, const char *name, bool setGlobally, bool instantly,
                                           CGSize size, CGPoint hotspot, size_t frameCount, CGFloat frameDuration,
                                           CFArrayRef images, int *seed);

extern CGError CGSCopyRegisteredCursorImages(CGSConnectionID cid, const char *name, CGSize *size, CGPoint *hotspot,
                                             size_t *frameCount, CGFloat *frameDuration,
                                             CFArrayRef *CF_RETURNS_RETAINED images);

extern CGError CoreCursorUnregisterAll(CGSConnectionID cid);

// the pointer size from System Settings, Accessibility, Display. 1 is normal, 4 is the largest.
extern CGError CGSGetCursorScale(CGSConnectionID cid, float *scale);
extern CGError CGSSetCursorScale(CGSConnectionID cid, float scale);
