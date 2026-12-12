/// Display helpers for subscription node rows (Happ-style names from URI fragment).
import '../models/vless_profile.dart';
import '../models/vless_types.dart';

class SubscriptionNodeDisplay {
  const SubscriptionNodeDisplay({required this.flag, required this.title});

  final String flag;
  final String title;
}

/// Happ-style: cascade icon = entry country (🇷🇺); direct = that country's flag.
SubscriptionNodeDisplay subscriptionNodeDisplay(String rawName) {
  final trimmed = rawName.trim();
  if (trimmed.isEmpty) {
    return const SubscriptionNodeDisplay(flag: '🌐', title: '');
  }

  final flags = _extractFlagPairs(trimmed);
  final hasRoute = _hasRouteArrow(trimmed);

  final String flag;
  if (flags.isEmpty) {
    flag = _flagFromCountryWords(trimmed, entryCountry: hasRoute);
  } else {
    flag = flags.first;
  }

  var title = trimmed;
  if (hasRoute && flags.isNotEmpty) {
    title = _stripLeadingFlagPair(trimmed);
  } else {
    title = _stripAllFlagPairs(trimmed);
  }
  title = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (title.isEmpty) title = trimmed;

  return SubscriptionNodeDisplay(flag: flag, title: title);
}

bool _hasRouteArrow(String text) {
  return text.contains('→') ||
      text.contains('->') ||
      text.contains('—>') ||
      text.contains('=>');
}

List<String> _extractFlagPairs(String text) {
  final runes = text.runes.toList();
  final flags = <String>[];
  for (var i = 0; i < runes.length; i++) {
    final r = runes[i];
    if (r >= 0x1F1E6 && r <= 0x1F1FF && i + 1 < runes.length) {
      final r2 = runes[i + 1];
      if (r2 >= 0x1F1E6 && r2 <= 0x1F1FF) {
        flags.add(String.fromCharCodes([r, r2]));
        i++;
      }
    }
  }
  return flags;
}

String _stripLeadingFlagPair(String text) {
  final runes = text.runes.toList();
  if (runes.length >= 2 &&
      runes[0] >= 0x1F1E6 &&
      runes[0] <= 0x1F1FF &&
      runes[1] >= 0x1F1E6 &&
      runes[1] <= 0x1F1FF) {
    var start = 2;
    while (start < runes.length && runes[start] == 0x20) {
      start++;
    }
    return String.fromCharCodes(runes.sublist(start));
  }
  return text;
}

String _stripAllFlagPairs(String text) {
  final runes = text.runes.toList();
  final out = <int>[];
  for (var i = 0; i < runes.length; i++) {
    final r = runes[i];
    if (r >= 0x1F1E6 && r <= 0x1F1FF && i + 1 < runes.length) {
      final r2 = runes[i + 1];
      if (r2 >= 0x1F1E6 && r2 <= 0x1F1FF) {
        i++;
        continue;
      }
    }
    out.add(r);
  }
  return String.fromCharCodes(out).trim();
}

String _flagFromCountryWords(String name, {bool entryCountry = false}) {
  final parts = name.split(RegExp(r'→|->|—>|=>'));
  final target = (entryCountry && parts.length > 1 ? parts.first : parts.length > 1 ? parts.last : name)
      .toLowerCase();
  if (target.contains('germany') || target.contains('герман')) return '🇩🇪';
  if (target.contains('netherlands') ||
      target.contains('нидерланд') ||
      target.contains('нідерланд')) {
    return '🇳🇱';
  }
  if (target.contains('france') || target.contains('франц')) return '🇫🇷';
  if (target.contains('russia') ||
      target.contains('росси') ||
      target.contains('росі')) {
    return '🇷🇺';
  }
  return '🌐';
}

String flagEmojiFromName(String name) =>
    subscriptionNodeDisplay(name).flag;

String vlessProtocolLabel(VlessProfile profile) {
  final parts = <String>['VLESS'];
  parts.add(transportToString(profile.transport).toUpperCase());
  if (profile.security.isNotEmpty && profile.security != 'none') {
    parts.add(profile.security.toUpperCase());
  }
  return parts.join(' / ');
}

/// Cascade-aware node name: the flag comes from the ENTRY country (`flagCountry`,
/// `ec=` param — where the node lives) while the title comes from the EXIT country
/// (`titleCountry`, `ct=` param — where traffic leaves). Falls back to the
/// fragment-derived display when the params are absent (non-cascade nodes), so
/// «🇷🇺 Россия (АВТО) #1 🔥» becomes «🇷🇺 Германия (АВТО) #1 🔥» for RU→DE cascades.
SubscriptionNodeDisplay subscriptionNodeDisplayFor(VlessProfile profile) {
  final titleCountry = (profile.titleCountry ?? '').trim();
  final flagCountry = (profile.flagCountry ?? '').trim();
  if (titleCountry.isEmpty && flagCountry.isEmpty) {
    return subscriptionNodeDisplay(profile.name);
  }
  final base = subscriptionNodeDisplay(profile.name);
  final flag = flagCountry.isNotEmpty ? _flagFromCountryWords(flagCountry) : base.flag;
  final title = titleCountry.isNotEmpty
      ? _withCountryTitle(base.title, titleCountry)
      : base.title;
  return SubscriptionNodeDisplay(flag: flag, title: title);
}

/// Rebuilds [baseTitle] as «`<country>` (АВТО)[ #N] 🔥» for the cascade exit [country].
/// The name is replaced with the exit country; «(АВТО)» is always present (added when
/// the source name lacked it, e.g. whitelist nodes named «Обход белых списков»); the
/// feed's «#N» and the SelfSteal «🔥» marker are preserved when present.
String _withCountryTitle(String baseTitle, String country) {
  final countryTitle = countryTitleRu(country);
  if (countryTitle.isEmpty) return baseTitle;
  final noFlag = _stripAllFlagPairs(baseTitle).trim();
  final hasAuto = RegExp(r'\((АВТО|AUTO)\)').hasMatch(noFlag);
  final hasFire = noFlag.contains('🔥');
  final num = RegExp(r'#(\d+)').firstMatch(noFlag)?.group(1);
  final buf = StringBuffer(countryTitle);
  if (!hasAuto) buf.write(' (АВТО)');
  if (num != null) buf.write(' #$num');
  if (hasFire) buf.write(' 🔥');
  return buf.toString();
}

/// EN country name (as emitted by the backend, e.g. "Germany") → RU display name.
/// Unknown / already-RU names pass through unchanged. Mirrors MiniAppSite's
/// `countryLabelRu` so a cascade exit country renders natively in AsteriaRay too.
String countryTitleRu(String country) {
  final key = country.trim();
  if (key.isEmpty) return '';
  return _countryNameEnToRu[key] ?? key;
}

const Map<String, String> _countryNameEnToRu = <String, String>{
  'Afghanistan': 'Афганистан',
  'Albania': 'Албания',
  'Algeria': 'Алжир',
  'Argentina': 'Аргентина',
  'Armenia': 'Армения',
  'Australia': 'Австралия',
  'Austria': 'Австрия',
  'Azerbaijan': 'Азербайджан',
  'Belarus': 'Беларусь',
  'Belgium': 'Бельгия',
  'Brazil': 'Бразилия',
  'Bulgaria': 'Болгария',
  'Canada': 'Канада',
  'Chile': 'Чили',
  'Colombia': 'Колумбия',
  'Croatia': 'Хорватия',
  'Cyprus': 'Кипр',
  'Czechia': 'Чехия',
  'Denmark': 'Дания',
  'Egypt': 'Египет',
  'Estonia': 'Эстония',
  'Finland': 'Финляндия',
  'France': 'Франция',
  'Georgia': 'Грузия',
  'Germany': 'Германия',
  'Greece': 'Греция',
  'Hong Kong': 'Гонконг',
  'Hungary': 'Венгрия',
  'Iceland': 'Исландия',
  'India': 'Индия',
  'Indonesia': 'Индонезия',
  'Iran': 'Иран',
  'Ireland': 'Ирландия',
  'Israel': 'Израиль',
  'Italy': 'Италия',
  'Japan': 'Япония',
  'Kazakhstan': 'Казахстан',
  'Kenya': 'Кения',
  'Kyrgyzstan': 'Кыргызстан',
  'Latvia': 'Латвия',
  'Lithuania': 'Литва',
  'Luxembourg': 'Люксембург',
  'Malaysia': 'Малайзия',
  'Mexico': 'Мексика',
  'Moldova': 'Молдова',
  'Mongolia': 'Монголия',
  'Montenegro': 'Черногория',
  'Netherlands': 'Нидерланды',
  'New Zealand': 'Новая Зеландия',
  'North Macedonia': 'Северная Македония',
  'Norway': 'Норвегия',
  'Pakistan': 'Пакистан',
  'Poland': 'Польша',
  'Portugal': 'Португалия',
  'Romania': 'Румыния',
  'Russia': 'Россия',
  'Serbia': 'Сербия',
  'Singapore': 'Сингапур',
  'Slovakia': 'Словакия',
  'Slovenia': 'Словения',
  'South Africa': 'ЮАР',
  'South Korea': 'Южная Корея',
  'Spain': 'Испания',
  'Sweden': 'Швеция',
  'Switzerland': 'Швейцария',
  'Taiwan': 'Тайвань',
  'Thailand': 'Таиланд',
  'Turkey': 'Турция',
  'Turkmenistan': 'Туркменистан',
  'Ukraine': 'Украина',
  'United Arab Emirates': 'ОАЭ',
  'United Kingdom': 'Великобритания',
  'United States': 'США',
  'Uzbekistan': 'Узбекистан',
  'Vietnam': 'Вьетнам',
};

String formatTrafficBytes(int bytes, {required bool useEnglish}) {
  if (bytes < 1024) return '$bytes ${useEnglish ? 'B' : 'Б'}';
  if (bytes < 1024 * 1024) {
    final v = (bytes / 1024).toStringAsFixed(bytes < 10 * 1024 ? 1 : 0);
    return '$v ${useEnglish ? 'KB' : 'КБ'}';
  }
  if (bytes < 1024 * 1024 * 1024) {
    final v = (bytes / (1024 * 1024)).toStringAsFixed(1);
    return '$v ${useEnglish ? 'MB' : 'МБ'}';
  }
  final v = (bytes / (1024 * 1024 * 1024)).toStringAsFixed(2);
  return '$v ${useEnglish ? 'GB' : 'ГБ'}';
}
