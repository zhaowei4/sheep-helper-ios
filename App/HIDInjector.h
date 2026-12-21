//
//  HIDInjector.h
//  通过 IOKit 私有 HID 接口向系统注入真实触摸事件（跨应用点击）
//  仅在具备平台权限的环境（TrollStore 安装 / 越狱）下可用。
//

#ifndef HIDInjector_h
#define HIDInjector_h

#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

/// 是否已成功加载 IOKit 注入符号并创建 HID 事件系统 client
bool hid_injector_available(void);

/// 在归一化坐标 (nx, ny)（0..1，左上角原点，竖屏坐标系）注入一次“按下 + 抬起”触摸（异步执行）
/// 返回 false 表示注入不可用
bool hid_injector_tap(double nx, double ny);

/// 若还有未抬起的触点，立即抬起
void hid_injector_release(void);

#ifdef __cplusplus
}
#endif

#endif /* HIDInjector_h */
