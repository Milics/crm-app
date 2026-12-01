{{flutter_js}}
{{flutter_build_config}}

// 🛡️ 极速直载启动器：
// 1. 彻底跳过不稳定的 ServiceWorker 拦截，直载核心渲染引擎与业务脚本，根治 iOS Safari 与 PWA 挂起问题
// 2. 将 canvasKitBaseUrl 与 fontFallbackBaseUrl 全部收敛至同源目录，彻底切断对境外 gstatic.com 的依赖
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "canvaskit/",
    fontFallbackBaseUrl: "fonts/",
  }
}).catch(function(err) {
  console.error("Flutter loader error:", err);
  if (window.showFatalError) {
    window.showFatalError("引擎加载失败: " + (err ? (err.message || err) : "未知错误"));
  }
});
