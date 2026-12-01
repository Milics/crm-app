{{flutter_js}}
{{flutter_build_config}}

// 🛡️ 极速可控启动器 (V1.0.12)：
// 彻底禁用易卡死的 ServiceWorker，将启动权交由 index.html 的多线 CDN 竞速 + 本地 CacheStorage 秒开引擎调度
window.__crmBootFlutter = function(opts) {
  opts = opts || {};
  if (opts.mainJsBlobUrl && _flutter.buildConfig && _flutter.buildConfig.builds && _flutter.buildConfig.builds[0]) {
    _flutter.buildConfig.builds[0].mainJsPath = opts.mainJsBlobUrl;
  }
  var cfg = {
    canvasKitBaseUrl: opts.canvasKitBaseUrl || "canvaskit/",
    fontFallbackBaseUrl: opts.fontFallbackBaseUrl || "fonts/",
  };
  if (opts.entrypointBaseUrl) {
    cfg.entrypointBaseUrl = opts.entrypointBaseUrl;
  }
  return _flutter.loader.load({
    config: cfg,
  }).catch(function(err) {
    console.error("Flutter loader error:", err);
    if (window.showFatalError) {
      window.showFatalError("引擎加载失败: " + (err ? (err.message || err) : "未知错误"));
    }
    throw err;
  });
};

if (typeof window.__onCrmBootstrapReady === 'function') {
  window.__onCrmBootstrapReady();
}
