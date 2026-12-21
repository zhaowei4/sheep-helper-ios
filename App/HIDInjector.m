//
//  HIDInjector.m
//  IOKit 私有 HID 数字器事件注入实现。
//
//  事件构造方式（全部通过 dlsym 动态解析，不依赖私有头文件，编译期无私有符号依赖）：
//    IOHIDEventSystemClientCreate
//    IOHIDEventSystemClientDispatchEvent
//    IOHIDEventCreateDigitizerEvent       (hand 事件)
//    IOHIDEventCreateDigitizerFingerEvent (finger 子事件)
//    IOHIDEventAppendEvent
//    IOHIDEventSetIntegerValue
//
//  字段/掩码常量来自 IOHIDEventTypes.h：
//    kIOHIDDigitizerEventTouch = 0x2, kIOHIDDigitizerEventIdentity = 0x20
//    kIOHIDDigitizerTransducerTypeHand = 1
//    kIOHIDEventFieldDigitizerIsDisplayIntegrated = (kIOHIDEventTypeDigitizer << 16) | 25
//
//  平台权限：需要平台应用权限（platform-application / com.apple.private.hid.client.event-dispatch）。
//

#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <dlfcn.h>
#import <math.h>
#include <mach/boolean.h>
#include <mach/mach_time.h>
#include <stdbool.h>
#include "HIDInjector.h"

typedef void *IOHIDEventSystemClientRef;
typedef void *IOHIDEventRef;
typedef double IOHIDFloat;

static IOHIDEventSystemClientRef gClient = NULL;
static dispatch_queue_t gQueue = NULL;
static bool gLoaded = false;
static bool gAvailable = false;
static bool gDown = false;
static double gDownX = 0.5;
static double gDownY = 0.5;

static IOHIDEventSystemClientRef (*pCreate)(CFAllocatorRef) = NULL;
static void (*pDispatch)(IOHIDEventSystemClientRef, IOHIDEventRef) = NULL;
static IOHIDEventRef (*pDigitizer)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
                                   uint32_t, uint32_t, IOHIDFloat, IOHIDFloat, IOHIDFloat,
                                   IOHIDFloat, IOHIDFloat, boolean_t, boolean_t, uint32_t) = NULL;
static IOHIDEventRef (*pFinger)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
                                IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat,
                                boolean_t, boolean_t, uint32_t) = NULL;
static void (*pAppend)(IOHIDEventRef, IOHIDEventRef, uint32_t) = NULL;
static void (*pSetInt)(IOHIDEventRef, uint32_t, int) = NULL;

static const uint32_t kDigTouch = 0x00000002u;
static const uint32_t kDigIdentity = 0x00000020u;
static const uint32_t kTransducerHand = 1u;
static const uint32_t kFieldIsDisplayIntegrated = ((((uint32_t)11) << 16) | 25u);

static void hid_load(void) {
    if (gLoaded) { return; }
    gLoaded = true;
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW);
    if (!ioKit) {
        NSLog(@"[SheepHelper] dlopen IOKit failed, HID injector unavailable");
        return;
    }
    pCreate = (IOHIDEventSystemClientRef (*)(CFAllocatorRef))dlsym(ioKit, "IOHIDEventSystemClientCreate");
    pDispatch = (void (*)(IOHIDEventSystemClientRef, IOHIDEventRef))dlsym(ioKit, "IOHIDEventSystemClientDispatchEvent");
    pDigitizer = (IOHIDEventRef (*)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
                                    uint32_t, uint32_t, IOHIDFloat, IOHIDFloat, IOHIDFloat,
                                    IOHIDFloat, IOHIDFloat, boolean_t, boolean_t, uint32_t))dlsym(ioKit, "IOHIDEventCreateDigitizerEvent");
    pFinger = (IOHIDEventRef (*)(CFAllocatorRef, uint64_t, uint32_t, uint32_t, uint32_t,
                                 IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat, IOHIDFloat,
                                 boolean_t, boolean_t, uint32_t))dlsym(ioKit, "IOHIDEventCreateDigitizerFingerEvent");
    pAppend = (void (*)(IOHIDEventRef, IOHIDEventRef, uint32_t))dlsym(ioKit, "IOHIDEventAppendEvent");
    pSetInt = (void (*)(IOHIDEventRef, uint32_t, int))dlsym(ioKit, "IOHIDEventSetIntegerValue");
    if (!pCreate || !pDispatch || !pDigitizer || !pFinger || !pAppend || !pSetInt) {
        NSLog(@"[SheepHelper] digitizer symbols missing, HID injector unavailable");
        return;
    }
    gClient = pCreate(kCFAllocatorDefault);
    gAvailable = (gClient != NULL);
    NSLog(@"[SheepHelper] HID injector %@", gAvailable ? @"ready" : @"client NULL");
}

static void hid_ensure_queue(void) {
    if (!gQueue) {
        gQueue = dispatch_queue_create("com.zhaowei4.sheephelper.hid",
                                       dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0));
    }
}

/// 发送一组手指事件（单指点击即 count=1；坐标为 0..1 归一化、左上角原点）
static void hid_dispatch_points(const double *xs, const double *ys, int count,
                                boolean_t range, boolean_t touch, uint32_t mask) {
    if (!gClient || !pDigitizer || !pFinger || !pAppend || !pSetInt || !pDispatch || count <= 0) { return; }
    uint64_t ts = mach_absolute_time();
    IOHIDEventRef hand = pDigitizer(kCFAllocatorDefault, ts, kTransducerHand, 0, 0, mask, 0,
                                    xs[0], ys[0], 0, 0, 0, range, touch, 0);
    if (!hand) { return; }
    pSetInt(hand, kFieldIsDisplayIntegrated, 1);
    for (int i = 0; i < count; i++) {
        // finger 0 保持 index=1 / identity=2，与参考实现一致
        IOHIDEventRef finger = pFinger(kCFAllocatorDefault, ts, (uint32_t)(i + 1), (uint32_t)(i + 2), mask,
                                       xs[i], ys[i], 0, 0, 0, range, touch, 0);
        if (!finger) { continue; }
        pSetInt(finger, kFieldIsDisplayIntegrated, 1);
        pAppend(hand, finger, 0);
        CFRelease(finger);
    }
    pDispatch(gClient, hand);
    CFRelease(hand);
}

static void hid_release_locked_on_queue(void) {
    if (!gDown) { return; }
    double ux[1] = {gDownX};
    double uy[1] = {gDownY};
    hid_dispatch_points(ux, uy, 1, 0, 0, kDigTouch | kDigIdentity);
    gDown = false;
}

bool hid_injector_available(void) {
    if (!gLoaded) { hid_load(); }
    return gAvailable;
}

bool hid_injector_tap(double nx, double ny) {
    if (!gLoaded) { hid_load(); }
    if (!gAvailable) { return false; }
    nx = fmin(fmax(nx, 0.0), 1.0);
    ny = fmin(fmax(ny, 0.0), 1.0);
    hid_ensure_queue();
    dispatch_async(gQueue, ^{
        hid_release_locked_on_queue();
        double xs[1] = {nx};
        double ys[1] = {ny};
        // 按下：range=1, touch=1
        hid_dispatch_points(xs, ys, 1, 1, 1, kDigTouch | kDigIdentity);
        gDown = true;
        gDownX = nx;
        gDownY = ny;
        // 60ms 后抬起：range=0, touch=0
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.06 * NSEC_PER_SEC)), gQueue, ^{
            hid_release_locked_on_queue();
        });
    });
    return true;
}

void hid_injector_release(void) {
    if (!gLoaded) { hid_load(); }
    if (!gAvailable) { return; }
    hid_ensure_queue();
    dispatch_async(gQueue, ^{
        hid_release_locked_on_queue();
    });
}
