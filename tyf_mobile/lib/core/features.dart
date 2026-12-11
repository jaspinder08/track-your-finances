/// Features held back from MVP 1. Each is built and tested, and turns on
/// here when it ships (the forecast is planned for TYF Pro in v1.1).
library;

/// The Forecast view: the next 12 months, what's coming up and
/// "Can we afford it?". Off by default: Analytics shows spending only.
/// Try it in a build with `--dart-define=TYF_FORECAST=true`.
const kForecastEnabled = bool.fromEnvironment('TYF_FORECAST');
