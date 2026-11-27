{{flutter_js}}
{{flutter_build_config}}

const buildVersion = {{flutter_service_worker_version}};
if (buildVersion) {
  for (const build of _flutter.buildConfig.builds) {
    if (build.mainJsPath) {
      build.mainJsPath += '?v=' + encodeURIComponent(buildVersion);
    }
  }
}

_flutter.loader.load({
  config: {canvasKitBaseUrl: new URL('canvaskit/', document.baseURI).href},
  ...(buildVersion && {
    serviceWorkerSettings: {serviceWorkerVersion: buildVersion},
  }),
});
