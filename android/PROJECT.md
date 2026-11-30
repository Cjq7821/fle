针对安卓构建一个测试应用，用于通过系统反馈的触摸参数估计手指相对屏幕的水平和垂直倾斜角度和大致遮挡区域。
应用名FLE，包名自己取，图标浅绿色背景，上面中央叠加material图标“手指”
布局：
针对手机竖屏布局，MD3风格，主题色绿色/浅绿色。
上部显示参数，参数包含：手指坐标，用于估计的系统反馈参数，垂直角度（手指轴线与屏幕夹角）及其置信度，水平角度（手指轴线在屏幕上的投影相对垂直参考线的夹角）及其置信度，

中部可视化显示遮挡估计的结果，区域显示一个圆角矩形，中央固定显示

下部是触摸区，正方形，边长为屏幕宽。中央显示“请在此触摸、滑动”。





硬件小米 15，最新系统。
本方案始终不使用摄像头。UI避让不做。不root。

reference from gpt

### 跨平台 App 手指遮挡估计：技术方案设计

我建议把它设计成一个独立的 Touch Occlusion Estimator（触摸遮挡估计器），核心目标不是单纯判断触摸点，而是估计：

* 用户的手指大致从哪个方向接近屏幕。

* 从用户视角看，手指可能遮挡的屏幕区域。

* 当 UI 元素处于该区域时，自动移动、弹出或调整布局。

* 在无法确定真实遮挡时，保守地避让，并给出估计置信度。

最重要的技术决策：采用“平台原生触摸数据 + 概率几何模型 + 跨平台 UI 避让层”的混合架构。

不要一开始就依赖摄像头，也不要把触摸椭圆直接当作手指在用户视角中的完整投影。前者成本高且存在隐私限制，后者会混淆接触区域和视觉遮挡区域。

### 一、先明确可实现的精度边界

普通手机 App 通常无法仅靠一次触摸，精确知道用户眼睛的位置、手指在屏幕上方的高度、手指三维姿态。因此，建议把输出分成三个等级。

Level 1：接触区域估计

直接利用触摸坐标、触摸椭圆尺寸和方向，得到接触区域附近的估计。

可靠的基础

Level 2：手指来向与遮挡区域预测

结合触摸位置、历史触摸轨迹、设备姿态和操作模式，估计手指从哪个方向伸入，以及 UI 应该避让的区域。

推荐 MVP 目标

Level 3：真实视觉遮挡预测

加入前置摄像头的眼睛位置估计、手指三维姿态估计或设备特定的传感能力，尝试重建用户视角下的遮挡。

增强版

需要特别说明：Level 2 是一种基于假设和统计规律的预测，不等于测量到了真实的遮挡。即使是 Level 3，如果手指被遮挡、摄像头视角不佳，也无法保证精确重建。

### 二、整体架构

建议以 Flutter 作为跨平台示例实现；如果最终使用 React Native，也可以沿用同一套数据结构和算法，只替换原生输入适配层。

```mermaid

flowchart TD
    A["Android / iOS 原生触摸事件"] --> B["平台适配层"]
    B --> C["统一触摸数据 TouchSample"]
    D["设备方向与姿态"] --> E["特征融合"]
    C --> E
    E --> F["手指来向概率估计"]
    E --> G["接触椭圆估计"]
    F --> H["遮挡区域预测器"]
    G --> H
    H --> I["遮挡区域 OcclusionRegion"]
    I --> J["UI 避让策略"]
    J --> K["移动 / 弹出 / 重排 / 不调整"]
    L["历史操作与可选用户校准"] --> E
```

建议拆成五个独立模块：

模块 | 职责
TouchAdapter | 从系统获取触摸事件，并转换成统一格式
DirectionEstimator | 估计手指来向及其置信度
OcclusionPredictor | 计算可能被遮挡的区域
AvoidanceEngine | 判断哪些 UI 元素需要避让
PlatformOverlay | 处理 Flutter 坐标、系统窗口和原生控件的差异

核心原则是：算法层不依赖 Flutter Widget、Android View 或 iOS UIView。 这样以后可以独立测试算法，甚至把它移植到鸿蒙或其他跨平台框架。

### 三、统一触摸数据结构

第一步不是写预测算法，而是确保不同平台的数据能够进入同一套模型。

建议统一成下面的结构：

```dart

class TouchSample {
  final double x;
  final double y;
  final double timestampMs;

  // 接触区域，统一使用逻辑像素
  final double? radiusMajor;
  final double? radiusMinor;
  final double? contactOrientation;

  // 可选的设备信息
  final double? pressure;
  final double? screenRotation;

  // 输入类型
  final String pointerType;

  const TouchSample({
    required this.x,
    required this.y,
    required this.timestampMs,
    this.radiusMajor,
    this.radiusMinor,
    this.contactOrientation,
    this.pressure,
    this.screenRotation,
    this.pointerType = 'touch',
  });
}
```

这里有三个实现细节。

* 坐标统一为 Flutter 逻辑像素，而不是混用物理像素、UIKit points 和设备原始像素。

* `null` 表示数据不可用，不要把缺失的触摸方向默认为 0°。

* 必须区分手指、触控笔、鼠标等输入类型。触控笔的方向数据不能直接套用到手指模型。

Android 的 `MotionEvent` 可以提供触摸区域的长短轴及方向；Flutter 的 `PointerEvent` 也暴露了接触椭圆相关字段。iOS 的 `UITouch` 提供近似触摸半径，但其方位角和高度角主要用于 Apple Pencil 等触控笔，并不意味着普通手指也有同样的方向数据。

### 四、如何估计手指方向

这里需要先定义一个容易混淆的概念。

* 触摸移动方向：手指在屏幕表面移动的方向。

* 手指来向：手指从哪个方向伸向屏幕。

* 遮挡延伸方向：手指接触点朝向手指主体、手掌一侧延伸的方向。

三者不等价。特别是用户轻点屏幕时，触摸轨迹可能几乎为零，因此不能把触摸移动方向直接当作手指来向。

我建议使用一个分阶段的概率估计器。

\### 1\. 第一阶段：提取特征

每次触摸至少提取：

* 触摸点在屏幕上的归一化位置 。

* 触摸椭圆的长轴、短轴、方向。

* 本次触摸是否存在移动轨迹。

* 手机当前横竖屏状态。

* 最近一段时间的操作位置分布。

归一化坐标为：

u=\\frac{x}{W},\\qquad v=\\frac{y}{H}

其中 是当前可用窗口的逻辑宽度和高度。

归一化的好处是，同一套模型可以适应不同分辨率和长宽比的手机。

\### 2\. 第二阶段：估计候选方向

可以先定义八个候选方向：

\### ↖

左上

\### ↑

上

\### ↗

右上

\### ←

左

\### •

中心

\### →

右

\### ↙

左下

\### ↓

下

\### ↘

右下

八方向只是第一版的离散近似；后续可以改为连续角度或二维概率分布。

用特征向量 表示当前触摸信息，模型输出八个候选方向的概率：

P(d_i\\mid z),\\quad i=1,\\ldots,8

MVP 阶段不需要神经网络。可以先用规则评分：

S_i=w_1T_i+w_2E_i+w_3H_i+w_4P_i

其中：

* ：历史轨迹对候选方向的支持程度。

* ：触摸椭圆方向与候选方向的相容程度。

* ：历史操作习惯对候选方向的支持程度。

* ：触摸位置、设备姿态等先验信息。

再将评分转换成归一化概率。各项权重必须通过测试数据校准，不能预设为普遍适用的固定常数。

注意：触摸椭圆的长轴不一定指向手指根部。 它只能作为一个弱特征，不能单独决定方向。

\### 3\. 第三阶段：估计手指主体所在的一侧

选出候选方向后，再将其转换成遮挡延伸方向。

例如，估计手指主体位于触摸点右下方，则遮挡区域的初始中心可以向右下方偏移：

c_{\\text{occ}}=p+\\lambda r\\,d

其中：

* ：触摸点。

* ：指向手指主体的单位向量。

* ：由触摸尺寸、设备校准和先验模型共同确定的尺度。

* ：控制遮挡区域中心的偏移量。

这只是一个二维近似。实际遮挡轮廓不一定是椭圆，也可能是狭长形状或不规则多边形。

\### 五、如何把方向转换成遮挡区域

这是整个方案里最值得独立设计的部分。

不要只返回一个中心点和半径。建议同时输出：

* `contactRegion`：触摸接触区域。

* `likelyOcclusionRegion`：最可能的遮挡区域。

* `conservativeRegion`：用于 UI 避让的保守区域。

* `confidence`：当前估计的置信度。

* `validity`：估计是否有效，以及数据是否不足。

\### 推荐的数据结构

```dart

class OcclusionEstimate {
  // 触摸点
  final double touchX;
  final double touchY;

  // 手指主体相对于触摸点的方向，弧度
  final double? directionRadians;

  // 方向估计的置信度，0～1
  final double confidence;

  // 最可能遮挡区域的边界框
  final Rect2 likelyBounds;

  // 用于保守避让的边界框
  final Rect2 conservativeBounds;

  // 是否有足够信息给出方向估计
  final bool directionReliable;

  const OcclusionEstimate({
    required this.touchX,
    required this.touchY,
    required this.directionRadians,
    required this.confidence,
    required this.likelyBounds,
    required this.conservativeBounds,
    required this.directionReliable,
  });
}

class Rect2 {
  final double left;
  final double top;
  final double right;
  final double bottom;

  const Rect2({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });
}
```

这里的 `Rect2` 只是一个简化的边界框。真实实现可以进一步使用椭圆、多边形或概率栅格来表达遮挡区域。

### 推荐使用概率区域，而不是硬边界

手指遮挡不是一个能被准确测量的二维圆形。建议将屏幕离散成网格，给每个位置分配被遮挡的概率：

O(x,y)=P(\\text{位置 }(x,y)\\text{ 被手指遮挡})

例如：

* ：高概率遮挡区域。

* ：不确定区域。

* ：低概率遮挡区域。

以上阈值仅为初始设计参数，应该通过实际测试调整。

然后生成两张掩码：

* 主要遮挡掩码：覆盖最可能被手指挡住的区域。

* 保守避让掩码：向外扩张，尽可能减少关键 UI 被遮挡的情况。

这种设计比一个固定半径的圆更容易扩展，也方便后续加入摄像头估计结果。

\### 六、UI 避让策略：不要让整个界面跟着手指跳动

即使遮挡估计准确，UI 的反应方式也决定了体验好不好。

建议给每个 UI 元素设置避让等级。

UI 类型 | 建议策略
文本输入光标、选区控制柄 | 使用专门的局部避让策略
长按菜单、上下文菜单 | 优先移动到触摸点附近的可见区域
Tooltip、悬浮提示 | 尽量放到遮挡区域之外
小型浮动按钮 | 仅在高概率遮挡时短距离移动
固定导航栏 | 默认不移动，避免布局抖动
正在拖动的对象 | 不随预测结果突然跳动

一个简单的决策流程如下：

```mermaid

flowchart TD
    A["收到触摸事件"] --> B["计算遮挡估计"]
    B --> C{"方向置信度足够？"}
    C -->|否| D["采用较小的通用避让区"]
    C -->|是| E["生成方向性遮挡区域"]
    D --> F["检查关键 UI 与区域是否相交"]
    E --> F
    F --> G{"存在遮挡冲突？"}
    G -->|否| H["保持原布局"]
    G -->|是| I["生成候选替代位置"]
    I --> J["检查屏幕边界和其他 UI"]
    J --> K["选择冲突最小的位置"]
    K --> L["平滑动画调整"]
```

我建议使用带滞回的决策规则，避免遮挡估计稍有波动，UI 就不断左右移动。例如，进入避让状态和退出避让状态采用不同的阈值，并对短时间内的估计进行平滑处理。

\### 七、跨平台的具体实现选择

![Flutter Logo PNG, AI, EPS, CDR, PDF, SVG - iconLogoVector](https://images.openai.com/static-rsc-4/u7o3agTVRb3108Xd5fLG1kpUGC7BCs8xJWNBgwKY77OsNCdfOFk9hULsPE0fPi5OwuoJ8qHCkja40qcDAUF4iq2rXdeKFEqjrzLs_O8aQ_ngdn0DG2Kutk6vZMLjUnUkPh6-iAHzmRDwMEJP4yfvgluAYNZPiLzsenQ66rO8OsfiPBw8kgFGAQccBwpvNMM9?purpose=fullsize)

方案 A：Flutter + Dart 核心算法

推荐

使用 `Listener` 获取 `PointerDownEvent`、`PointerMoveEvent` 等事件，先实现统一的触摸采集和 UI 避让。Flutter 的 `PointerEvent` 提供位置、接触半径、方向等字段，但实际值受平台和设备影响。

如果需要读取 Android 原始触摸属性，再通过 Platform Channel 或 FFI 连接原生实现。

![🚀 Setting Up Your React Native Development Environment - DEV Community](https://images.openai.com/static-rsc-4/v4ba1rH1ZH-vqckYigqzzkvHr-0wIEc4IEF1ueJD6u3Z65DWkSM1d9PaOj8dXILrFq0Frv9eQHpnifzr-UwLPhMRM-fZG_L0DX2lj-hhgxreX8R4UFnU0C9AE8_v7pAEBA7RoeBCMUY-NrWu8wftvIx-FJHoTLrrGCXBL580_3VRnQt4mmiallPddznsMLSr?purpose=fullsize)

方案 B：React Native + TypeScript

如果你的应用已有 React Native 技术栈，可以将预测算法写成独立的 TypeScript 模块，使用原生模块获取平台特有数据。UI 避让逻辑则由 React Native 层负责。

\### 原生适配层要做什么？

Android 侧可以读取 `MotionEvent` 中的接触区域长短轴、方向以及触摸轨迹。需要检查设备实际报告的值是否有效，不能假设所有设备都能提供高质量的触摸几何数据。

iOS 侧可以读取 `UITouch` 的位置、近似触摸半径和时间等信息。普通手指触摸不应依赖 Apple Pencil 的方位角、高度角等字段来判断手指朝向。

跨平台不意味着各平台能获得相同的信息。 因此建议在统一数据结构中保留可选字段，并让预测算法能够在数据不完整时正常运行。

\### 八、MVP 开发计划

我会将第一个版本限制在四个阶段，不引入机器学习或摄像头。

\### 01

基础

触摸数据采集与可视化

实现统一触摸模型，实时显示触摸点、接触椭圆、历史轨迹。记录不同设备上的字段有效率。

验收：缺失字段不会导致崩溃，坐标转换正确。

\### 02

估计

八方向概率模型

加入触摸位置、椭圆特征和可用轨迹，输出方向概率与置信度。对信息不足的情况允许返回未知方向。

验收：可以区分模型判断和无法判断的情况。

\### 03

避让

遮挡区域与 UI 冲突检测

先用椭圆和方向性区域构造近似遮挡掩码，再检测弹出菜单、Tooltip 等组件是否与其冲突。

验收：UI 不会因连续触摸产生明显抖动。

\### 04

验证

多设备实测与误差校准

测试左手、右手、双手、横屏、不同触摸位置和不同握持姿势。通过独立摄像设备记录实际遮挡轮廓作为参考标注。

验收：统计遮挡区域召回率、误避让率和方向判断准确率。

\### 九、如何验证算法真的有效？

这类项目很容易出现“动画看起来很合理，但实际上预测不准”的情况，所以应把视觉效果和预测精度分开评价。

指标 | 测量目的
方向准确率 | 预测的手指主体方向是否正确
遮挡区域召回率 | 实际被遮挡的区域有多少被模型覆盖
遮挡区域 IoU | 预测区域与实测区域的重合程度
误避让率 | 实际没有被挡住的 UI，有多少被不必要地移动
响应延迟 | 从触摸发生到 UI 完成调整的时间

测试时需要区分两种目标：

* 如果你更在意尽量不遮挡关键 UI，可以优先提高遮挡区域召回率，接受一定程度的额外避让。

* 如果你更在意界面稳定、少跳动，则应降低误避让率，并允许一部分低置信度触摸不触发调整。

真实遮挡轮廓最好通过外部摄像机从用户眼睛附近的视角采集，再映射到屏幕坐标。只看触摸椭圆无法获得可靠的真实遮挡标签。

\### 十、后续升级：何时引入摄像头？

只有在基础模型已经证明不足时，才建议加入前置摄像头。

增强版可以尝试：

* 检测用户脸部和眼睛的大致位置。

* 在允许的条件下估计手指姿态或手指主体区域。

* 根据眼睛位置，将手指轮廓投影到屏幕坐标系。

* 与触摸传感器提供的接触点进行融合。

不过，前置摄像头通常并不位于用户眼睛的视线位置，手指也可能挡住摄像头视野；而且普通 App 无法保证持续获得摄像头数据。因此这只能作为可选增强模块，而不是跨平台基础能力。

\### 最终建议

先把项目做成一个可独立验证的遮挡预测 SDK，而不是直接做进某个具体 UI 组件：

* 核心算法：Dart 或 TypeScript。

* 平台适配：Flutter 统一事件 + 可选原生数据。

* 模型输出：方向概率、主要遮挡区域、保守避让区域和置信度。

* UI 策略：只对明确支持避让的组件生效。

* 验证方式：真实遮挡标注 + 多设备测试。

最关键的风险不是计算能力，而是普通触摸事件本身缺少三维信息。第一版应该明确区分“传感器实际测得的数据”和“模型推断出来的数据”，这样以后无论增加机器学习、用户校准还是摄像头，都不需要推翻整体架构。
