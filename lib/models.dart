/// Bazi saglayicilar oynatici olmayan istemcileri engelledigi icin
/// VLC gibi gorunen bir User-Agent kullaniyoruz.
const String kUserAgent = 'VLC/3.0.20 LibVLC/3.0.20';

enum SourceType { m3uUrl, m3uFile, xtream }

enum ContentType { live, movie, series }

/// Xtream'de film/dizi kategorisi. Icerigi kategori secilince yuklenir.
class LazyCat {
  const LazyCat({
    required this.id,
    required this.type,
    required this.country,
    required this.group,
    this.name = '',
    this.order = 0,
  });

  final String id;
  final ContentType type;
  final String country;
  final String group;

  /// Saglayicinin yazdigi tam kategori adi, ornek: "TR/Film ⚡ Aksiyon Filmleri".
  /// Bos ise [group] gosterilir.
  final String name;

  /// Saglayici listesindeki sirasi (0'dan baslar).
  final int order;

  String get key => '${type.name}:$id';

  /// Kenar cubugunda gorunen ad.
  String get title => name.trim().isNotEmpty ? name.trim() : group;

  /// Kategori secimi icin anahtar; bu kategoriden gelen icerigin
  /// [Channel.catId] alani ile ayni bicimdedir (bkz. liveCatKey).
  String get flatKey => 'id:$id';
}

class PlaylistSource {
  const PlaylistSource({
    required this.id,
    required this.name,
    required this.type,
    required this.url,
    this.username,
    this.password,
    this.epgUrl,
  });

  final String id;
  final String name;
  final SourceType type;

  /// M3U linki, M3U dosya yolu ya da Xtream sunucu adresi.
  final String url;
  final String? username;
  final String? password;
  final String? epgUrl;

  PlaylistSource copyWith({String? url}) => PlaylistSource(
        id: id,
        name: name,
        type: type,
        url: url ?? this.url,
        username: username,
        password: password,
        epgUrl: epgUrl,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.name,
        'url': url,
        'username': username,
        'password': password,
        'epgUrl': epgUrl,
      };

  factory PlaylistSource.fromJson(Map<String, dynamic> j) => PlaylistSource(
        id: j['id'] as String,
        name: j['name'] as String,
        type: SourceType.values.byName(j['type'] as String),
        url: j['url'] as String,
        username: j['username'] as String?,
        password: j['password'] as String?,
        epgUrl: j['epgUrl'] as String?,
      );
}

/// Dizinin tek bir bolumu.
class Episode {
  const Episode({
    required this.title,
    required this.season,
    required this.number,
    required this.url,
    this.plot,
    this.duration,
  });

  final String title;
  final int season;
  final int number;
  final String url;
  final String? plot;
  final String? duration;

  Map<String, dynamic> toJson() => {
        't': title,
        's': season,
        'n': number,
        'u': url,
        'p': plot,
        'd': duration,
      };

  factory Episode.fromJson(Map<String, dynamic> j) => Episode(
        title: j['t'] as String,
        season: j['s'] as int,
        number: j['n'] as int,
        url: j['u'] as String,
        plot: j['p'] as String?,
        duration: j['d'] as String?,
      );
}

/// Canli kanal, film ya da dizi. Dizilerde [url] bos olur; bolumler
/// [episodes] icinde (M3U) ya da [seriesId] ile sonradan (Xtream) gelir.
class Channel {
  const Channel({
    required this.name,
    required this.url,
    required this.group,
    this.country = 'Diğer',
    this.type = ContentType.live,
    this.logo,
    this.tvgId,
    this.userAgent,
    this.referrer,
    this.altUrl,
    this.seriesId,
    this.episodes,
    this.plot,
    this.year,
    this.rating,
    this.catId,
    this.catName,
    this.catOrder,
    this.added,
  });

  final String name;
  final String url;
  final String group;
  final String country;
  final ContentType type;
  final String? logo;
  final String? tvgId;
  final String? userAgent;
  final String? referrer;

  /// Ana adres acilmazsa denenecek ikinci adres (Xtream icin .m3u8).
  final String? altUrl;
  final String? seriesId;
  final List<Episode>? episodes;
  final String? plot;
  final String? year;
  final String? rating;

  /// Canli kanalda saglayicinin kendi kategorisi: Xtream kategori numarasi,
  /// kategorinin tam adi (ornek: "TR ⚡ Ulusal [ QHD ]") ve saglayici listesindeki
  /// sirasi. M3U'da ad "group-title", sira ilk goruldugu siradir. Eski
  /// onbellekte bulunmayabilir (null).
  final String? catId;
  final String? catName;
  final int? catOrder;

  /// Saglayicinin listeye ekleme zamani (Unix saniyesi); "Son eklenenler"
  /// siralamasi icin. Bilinmiyorsa null.
  final int? added;

  /// Favoriler icin kararli anahtar.
  String get key {
    if (url.isNotEmpty) return url;
    if (seriesId != null) return 'series:$seriesId';
    return 'series:$name|$group|$country';
  }

  Map<String, dynamic> toJson() => {
        'n': name,
        'u': url,
        'g': group,
        'c': country,
        't': type.name,
        'l': logo,
        'i': tvgId,
        'ua': userAgent,
        'r': referrer,
        'a': altUrl,
        'sid': seriesId,
        'p': plot,
        'y': year,
        'rt': rating,
        if (catId != null) 'ci': catId,
        if (catName != null) 'cn': catName,
        if (catOrder != null) 'co': catOrder,
        if (added != null) 'ad': added,
        if (episodes != null) 'ep': episodes!.map((e) => e.toJson()).toList(),
      };

  factory Channel.fromJson(Map<String, dynamic> j) => Channel(
        name: j['n'] as String,
        url: j['u'] as String,
        group: j['g'] as String,
        country: (j['c'] as String?) ?? 'Diğer',
        type: ContentType.values.byName((j['t'] as String?) ?? 'live'),
        logo: j['l'] as String?,
        tvgId: j['i'] as String?,
        userAgent: j['ua'] as String?,
        referrer: j['r'] as String?,
        altUrl: j['a'] as String?,
        seriesId: j['sid'] as String?,
        plot: j['p'] as String?,
        year: j['y'] as String?,
        rating: j['rt'] as String?,
        catId: j['ci'] as String?,
        catName: j['cn'] as String?,
        catOrder: (j['co'] as num?)?.toInt(),
        added: (j['ad'] as num?)?.toInt(),
        episodes: (j['ep'] as List?)
            ?.map((e) => Episode.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class Programme {
  const Programme({
    required this.start,
    required this.stop,
    required this.title,
    this.desc,
  });

  /// Her ikisi de UTC.
  final DateTime start;
  final DateTime stop;
  final String title;
  final String? desc;
}
