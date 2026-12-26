import 'package:flutter/foundation.dart';

/// Esem l app lal servers l free. L browser byeb3at esmo la7alo, w hayda l header bi wa22ef l talab.
Map<String, String> get agent =>
    kIsWeb ? const {} : const {'User-Agent': 'FeyyeOusal/0.10 (com.feyyeousal.feyye_ousal)'};
