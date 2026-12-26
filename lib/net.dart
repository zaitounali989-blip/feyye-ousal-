import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Esem l app lal servers l free. L browser byeb3at esmo la7alo, w hayda l header bi wa22ef l talab.
Map<String, String> get agent =>
    kIsWeb ? const {} : const {'User-Agent': 'FeyyeOusal/0.12 (com.feyyeousal.feyye_ousal)'};

/// Ma wsolna 3al server abadan (mesh server radd bi ghalat).
bool isOffline(Object e) =>
    e is TimeoutException || (e is http.ClientException && !e.message.startsWith('HTTP '));
