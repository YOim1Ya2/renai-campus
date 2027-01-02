# 仁爱校园 Release R8/ProGuard keep 规则。
# Flutter Gradle 插件会为 Release 开启 R8 压缩、混淆与资源收缩；以下规则只保留
# 反射/WebView 回调/状态边界，不使用全局 -dontwarn 或整包 keep。

# 保留泛型、运行时注解、内部类与闭包元数据，供 WebView 桥接与序列化边界使用。
-keepattributes Signature,*Annotation*,InnerClasses,EnclosingMethod,JavascriptInterface

# 水码模块：dom.js 通过 evaluateJavascript 注入/读取结果，没有 @JavascriptInterface；
# WebViewClient/WebChromeClient 的页面回调由系统调用，保留其实现与回调方法名。
-keep class io.github.yoim1ya2.renaicampus.water.** extends android.webkit.WebViewClient { *; }
-keep class io.github.yoim1ya2.renaicampus.water.** extends android.webkit.WebChromeClient { *; }

# 快递模块：拼多多、淘宝、京东、顺丰相关 WebView 的 JS 桥接与页面回调。
# 仅保留带 @JavascriptInterface 的类及其注解方法，以及实际继承 WebView 回调基类的类。
-keepclasseswithmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keep class com.aggapp.app.ui.** extends android.webkit.WebViewClient { *; }
-keep class com.aggapp.app.ui.** extends android.webkit.WebChromeClient { *; }

# 快递实体边界：当前使用 org.json / kotlinx.serialization JsonElement 手工解析，
# 没有 Gson/Moshi/Fastjson/Retrofit/Jsoup/反射映射；保留实体以稳定后续序列化边界。
-keep class com.aggapp.core.model.** { *; }

# 无障碍助手：系统按 Manifest 实例化 Service；保留服务与关联状态/快照类，
# 避免枚举 when 映射、嵌套状态类或回调成员在 R8 优化后被裁掉。
-keep class io.github.yoim1ya2.renaicampus.assist.CampusAssistAccessibilityService { *; }
-keep class io.github.yoim1ya2.renaicampus.assist.WaterCodeTaskState { *; }
-keep class io.github.yoim1ya2.renaicampus.assist.WaterCodeTaskState$* { *; }
-keep class io.github.yoim1ya2.renaicampus.assist.WaterLinkCaptureState { *; }
-keep class io.github.yoim1ya2.renaicampus.assist.WaterLinkCaptureState$* { *; }

# 桌面课表小组件：系统按 Manifest 实例化并通过 home_widget 反射定位 Provider 类。
-keep class io.github.yoim1ya2.renaicampus.widget.TodayScheduleWidgetProvider { *; }

# 上课提醒：系统按 Manifest 实例化广播接收器。
-keep class io.github.yoim1ya2.renaicampus.reminder.ClassReminderReceiver { *; }
-keep class io.github.yoim1ya2.renaicampus.reminder.ClassReminderBootReceiver { *; }
