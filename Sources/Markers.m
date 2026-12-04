#import "Markers.h"
#import <CoreGraphics/CoreGraphics.h>
NSArray<NSNumber *> *VisibleIDs(void) {
    CFArrayRef ids=CGWindowListCreate(kCGWindowListOptionOnScreenOnly|kCGWindowListExcludeDesktopElements,kCGNullWindowID);
    if (!ids) return @[];
    CFIndex count=CFArrayGetCount(ids);
    NSMutableArray *result=[NSMutableArray arrayWithCapacity:count];
    for(CFIndex i=0;i<count;i++) [result addObject:@((CGWindowID)(uintptr_t)CFArrayGetValueAtIndex(ids,i))];
    CFRelease(ids);
    return result;
}
