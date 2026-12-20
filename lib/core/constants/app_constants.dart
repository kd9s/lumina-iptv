class AppConstants {
  AppConstants._();

  static const String appNameEn = 'Lumina IPTV';
  static const String appNameAr = 'لومينا IPTV';
  static const String defaultUserAgent = 'VLC/3.0.20 LibVLC/3.0.20';
  static const String defaultSyncEndpoint =
      'https://lumina-iptv-sync.killua4113.workers.dev';

  static const List<double> playbackSpeeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  static const List<String> adultCategoryKeywords = [
    '18+',
    '+18',
    'adult',
    'xxx',
    'porn',
    'erotic',
    'for adults',
    'للكبار',
    'بالغين',
  ];

  static const String demoM3uContent = '''#EXTM3U url-tvg=""
#EXTINF:-1 tvg-id="aljaz.ar" tvg-name="Al Jazeera Arabic" tvg-logo="https://upload.wikimedia.org/wikipedia/en/thumb/f/f2/Aljazeera_eng.svg/200px-Aljazeera_eng.svg.png" group-title="أخبار عربية | Arabic News",الجزيرة الإخبارية HD
https://live-hls-web-aja.getaj.net/AJA/index.m3u8
#EXTINF:-1 tvg-id="aljaz.en" tvg-name="Al Jazeera English" tvg-logo="https://upload.wikimedia.org/wikipedia/en/thumb/f/f2/Aljazeera_eng.svg/200px-Aljazeera_eng.svg.png" group-title="Global News | أخبار عالمية",Al Jazeera English HD
https://live-hls-web-aje.getaj.net/AJE/index.m3u8
#EXTINF:-1 tvg-id="aljaz.doc" tvg-name="Al Jazeera Documentary" tvg-logo="https://upload.wikimedia.org/wikipedia/en/thumb/f/f2/Aljazeera_eng.svg/200px-Aljazeera_eng.svg.png" group-title="وثائقيات | Documentary",الجزيرة الوثائقية HD
https://live-hls-web-ajd.getaj.net/AJD/index.m3u8
#EXTINF:-1 tvg-id="aljaz.mub" tvg-name="Al Jazeera Mubasher" tvg-logo="https://upload.wikimedia.org/wikipedia/en/thumb/f/f2/Aljazeera_eng.svg/200px-Aljazeera_eng.svg.png" group-title="أخبار عربية | Arabic News",الجزيرة مباشر HD
https://live-hls-web-ajm.getaj.net/AJM/index.m3u8
#EXTINF:-1 tvg-id="dw.ar" tvg-name="DW Arabic" tvg-logo="https://upload.wikimedia.org/wikipedia/commons/thumb/7/75/Deutsche_Welle_symbol_2012.svg/200px-Deutsche_Welle_symbol_2012.svg.png" group-title="أخبار عربية | Arabic News",DW عربية HD
https://dwamdstream103.akamaized.net/hls/live/2015526/dwstream103/index.m3u8
#EXTINF:-1 tvg-id="nasa.tv" tvg-name="NASA TV" tvg-logo="https://upload.wikimedia.org/wikipedia/commons/thumb/e/e5/NASA_logo.svg/200px-NASA_logo.svg.png" group-title="وثائقيات | Documentary",NASA TV Public HD
https://ntv1.akamaized.net/hls/live/2014075/NASA-NTV1-HLS/master.m3u8
#EXTINF:-1 tvg-id="redbull.tv" tvg-name="Red Bull TV" tvg-logo="https://upload.wikimedia.org/wikipedia/commons/thumb/2/22/Red_Bull_TV_logo.svg/200px-Red_Bull_TV_logo.svg.png" group-title="رياضة | Sports",Red Bull TV 1080p
https://rbmn-live.akamaized.net/hls/live/590964/BoRB-AT/master.m3u8
#EXTINF:-1 tvg-id="vod.bigbuck" tvg-name="Big Buck Bunny" tvg-logo="https://upload.wikimedia.org/wikipedia/commons/thumb/c/c5/Big_buck_bunny_poster_big.jpg/330px-Big_buck_bunny_poster_big.jpg" group-title="أفلام تجريبية | Demo Movies",Big Buck Bunny (2008) 4K Demo
https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8
#EXTINF:-1 tvg-id="vod.sintel" tvg-name="Sintel" tvg-logo="https://upload.wikimedia.org/wikipedia/commons/thumb/8/8f/Sintel_poster.jpg/330px-Sintel_poster.jpg" group-title="أفلام تجريبية | Demo Movies",Sintel (2010) Open Movie
https://bitdash-a.akamaihd.net/content/sintel/hls/playlist.m3u8
#EXTINF:-1 tvg-id="vod.tears" tvg-name="Tears of Steel" tvg-logo="https://upload.wikimedia.org/wikipedia/commons/thumb/7/70/Tears_of_Steel_poster.jpg/330px-Tears_of_Steel_poster.jpg" group-title="أفلام تجريبية | Demo Movies",Tears of Steel (2012) Sci-Fi
https://demo.unified-streaming.com/k8s/features/stable/video/tears-of-steel/tears-of-steel.ism/.m3u8
#EXTINF:-1 tvg-id="ser.demo.1" tvg-name="Blender Anthology S01E01" tvg-logo="https://upload.wikimedia.org/wikipedia/commons/thumb/c/c5/Big_buck_bunny_poster_big.jpg/330px-Big_buck_bunny_poster_big.jpg" group-title="مسلسلات تجريبية | Demo Series",Blender Anthology S01E01 - Big Buck Bunny
https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8
#EXTINF:-1 tvg-id="ser.demo.2" tvg-name="Blender Anthology S01E02" tvg-logo="https://upload.wikimedia.org/wikipedia/commons/thumb/8/8f/Sintel_poster.jpg/330px-Sintel_poster.jpg" group-title="مسلسلات تجريبية | Demo Series",Blender Anthology S01E02 - Sintel
https://bitdash-a.akamaihd.net/content/sintel/hls/playlist.m3u8
''';
}
