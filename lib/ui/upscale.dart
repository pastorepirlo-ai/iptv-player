import 'package:flutter/painting.dart' show FilterQuality;

import '../services/play_options.dart' show UpscaleFilter;

/// Ayardaki buyutme kalitesinin Flutter karsiligi: yuksek = bikubik (keskin),
/// hafif = bilineer (Flutter'in eski varsayilani).
FilterQuality upscaleQuality(UpscaleFilter u) =>
    u == UpscaleFilter.high ? FilterQuality.high : FilterQuality.low;
