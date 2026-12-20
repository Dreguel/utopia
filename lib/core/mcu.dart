import 'app_state.dart';
import 'models.dart';
import 'tmdb.dart';

/// Un titre du marathon Marvel, dans l'ordre de ta liste « MCU – Ordre chronologique ».
class McuEntry {
  final int n;
  final String label; // tel qu'écrit dans ta liste
  final String kind; // 'm' film, 's' série, 'x' court-métrage / web-série (pas sur un serveur IPTV)
  final String fr, en, year;
  final List<String> aliases;
  final bool bonus;
  const McuEntry(this.n, this.label, this.kind, this.fr, this.en, this.year, this.aliases, {this.bonus = false});
}

/// Liste reprise de ton doc (vidéo TikTok de sachampa) : 140 titres + Avengers : Doomsday à la fin.
const mcuOrder = <McuEntry>[
  McuEntry(1, "Eyes of Wakanda – saison 1 (série animée, 4 épisodes)", 's', "Eyes of Wakanda", "Eyes of Wakanda", '2025', []),
  McuEntry(2, "Captain America : First Avenger", 'm', "Captain America : First Avenger", "Captain America: The First Avenger", '2011', []),
  McuEntry(3, "Agent Carter (one-shot, court-métrage)", 'x', "", "", '', []),
  McuEntry(4, "Agent Carter – saisons 1 et 2 (série)", 's', "Agent Carter", "Marvel's Agent Carter", '2015', []),
  McuEntry(5, "X-Men : Le Commencement – bonus", 'm', "X-Men : Le Commencement", "X-Men: First Class", '2011', [], bonus: true),
  McuEntry(6, "X-Men Origins : Wolverine – bonus", 'm', "X-Men Origins : Wolverine", "X-Men Origins: Wolverine", '2009', [], bonus: true),
  McuEntry(7, "X-Men : Days of Future Past – bonus", 'm', "X-Men : Days of Future Past", "X-Men: Days of Future Past", '2014', [], bonus: true),
  McuEntry(8, "X-Men : Apocalypse – bonus", 'm', "X-Men : Apocalypse", "X-Men: Apocalypse", '2016', [], bonus: true),
  McuEntry(9, "X-Men : Dark Phoenix – bonus", 'm', "X-Men : Dark Phoenix", "Dark Phoenix", '2019', [], bonus: true),
  McuEntry(10, "Captain Marvel", 'm', "Captain Marvel", "Captain Marvel", '2019', []),
  McuEntry(11, "X-Men : la série animée – les 5 saisons – bonus", 's', "X-Men", "X-Men: The Animated Series", '1992', ["X-Men : la série animée"], bonus: true),
  McuEntry(12, "Blade – bonus · HBO Max", 'm', "Blade", "Blade", '1998', [], bonus: true),
  McuEntry(13, "X-Men – bonus", 'm', "X-Men", "X-Men", '2000', [], bonus: true),
  McuEntry(14, "Spider-Man (Tobey Maguire) – bonus · Sony", 'm', "Spider-Man", "Spider-Man", '2002', [], bonus: true),
  McuEntry(15, "Blade II – bonus · hors Disney+", 'm', "Blade II", "Blade II", '2002', [], bonus: true),
  McuEntry(16, "Madame Web – bonus · Sony", 'm', "Madame Web", "Madame Web", '2024', [], bonus: true),
  McuEntry(17, "X-Men 2 – bonus", 'm', "X-Men 2", "X2", '2003', ["X2 : X-Men United"], bonus: true),
  McuEntry(18, "Daredevil (2003, Ben Affleck) – bonus", 'm', "Daredevil", "Daredevil", '2003', [], bonus: true),
  McuEntry(19, "Spider-Man 2 – bonus · Sony", 'm', "Spider-Man 2", "Spider-Man 2", '2004', [], bonus: true),
  McuEntry(20, "Blade : Trinity – bonus · hors Disney+", 'm', "Blade : Trinity", "Blade: Trinity", '2004', [], bonus: true),
  McuEntry(21, "Elektra – bonus", 'm', "Elektra", "Elektra", '2005', [], bonus: true),
  McuEntry(22, "Les 4 Fantastiques (2005) – bonus", 'm', "Les 4 Fantastiques", "Fantastic Four", '2005', ["Les Quatre Fantastiques"], bonus: true),
  McuEntry(23, "X-Men : L’Affrontement final – bonus", 'm', "X-Men : L'Affrontement final", "X-Men: The Last Stand", '2006', [], bonus: true),
  McuEntry(24, "Ghost Rider – bonus · Sony", 'm', "Ghost Rider", "Ghost Rider", '2007', [], bonus: true),
  McuEntry(25, "Spider-Man 3 – bonus · Sony", 'm', "Spider-Man 3", "Spider-Man 3", '2007', [], bonus: true),
  McuEntry(26, "Les 4 Fantastiques et le Surfer d’argent – bonus", 'm', "Les 4 Fantastiques et le Surfer d'argent", "Fantastic Four: Rise of the Silver Surfer", '2007', [], bonus: true),
  McuEntry(27, "Iron Man", 'm', "Iron Man", "Iron Man", '2008', []),
  McuEntry(28, "Iron Man 2", 'm', "Iron Man 2", "Iron Man 2", '2010', []),
  McuEntry(29, "L’Incroyable Hulk", 'm', "L'Incroyable Hulk", "The Incredible Hulk", '2008', []),
  McuEntry(30, "Hulk (2003, Ang Lee) – bonus, facultatif d’après la vidéo · location", 'm', "Hulk", "Hulk", '2003', [], bonus: true),
  McuEntry(31, "A Funny Thing Happened on the Way to Thor’s Hammer (one-shot)", 'x', "", "", '', []),
  McuEntry(32, "Thor", 'm', "Thor", "Thor", '2011', []),
  McuEntry(33, "The Consultant (one-shot)", 'x', "", "", '', []),
  McuEntry(34, "Ghost Rider : L’Esprit de vengeance – bonus · Sony", 'm', "Ghost Rider : L'Esprit de vengeance", "Ghost Rider: Spirit of Vengeance", '2012', [], bonus: true),
  McuEntry(35, "Avengers", 'm', "Avengers", "The Avengers", '2012', []),
  McuEntry(36, "Item 47 (one-shot)", 'x', "", "", '', []),
  McuEntry(37, "The Amazing Spider-Man (Andrew Garfield) – bonus · Sony", 'm', "The Amazing Spider-Man", "The Amazing Spider-Man", '2012', [], bonus: true),
  McuEntry(38, "Iron Man 3", 'm', "Iron Man 3", "Iron Man 3", '2013', []),
  McuEntry(39, "Longue vie au roi (one-shot)", 'x', "", "", '', []),
  McuEntry(40, "Agents of S.H.I.E.L.D. – saison 1, épisodes 1 à 7", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(41, "Thor : Le Monde des ténèbres", 'm', "Thor : Le Monde des ténèbres", "Thor: The Dark World", '2013', []),
  McuEntry(42, "Agents of S.H.I.E.L.D. – saison 1, épisodes 8 à 16", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(43, "Wolverine : Le Combat de l’immortel – bonus", 'm', "Wolverine : Le Combat de l'immortel", "The Wolverine", '2013', [], bonus: true),
  McuEntry(44, "Captain America : Le Soldat de l’hiver", 'm', "Captain America : Le Soldat de l'hiver", "Captain America: The Winter Soldier", '2014', []),
  McuEntry(45, "Agents of S.H.I.E.L.D. – saison 1, épisodes 17 à 22", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(46, "The Amazing Spider-Man : Le Destin d’un héros – bonus · Sony", 'm', "The Amazing Spider-Man : Le Destin d'un héros", "The Amazing Spider-Man 2", '2014', [], bonus: true),
  McuEntry(47, "Les Gardiens de la Galaxie", 'm', "Les Gardiens de la Galaxie", "Guardians of the Galaxy", '2014', []),
  McuEntry(48, "Les Gardiens de la Galaxie Vol. 2", 'm', "Les Gardiens de la Galaxie Vol. 2", "Guardians of the Galaxy Vol. 2", '2017', []),
  McuEntry(49, "I Am Groot – saisons 1 et 2 (courts animés)", 's', "Je s'appelle Groot", "I Am Groot", '2022', []),
  McuEntry(50, "Daredevil – saison 1 (Netflix)", 's', "Daredevil", "Marvel's Daredevil", '2015', ["Daredevil"]),
  McuEntry(51, "Jessica Jones – saison 1", 's', "Jessica Jones", "Marvel's Jessica Jones", '2015', []),
  McuEntry(52, "Avengers : L’Ère d’Ultron", 'm', "Avengers : L'Ère d'Ultron", "Avengers: Age of Ultron", '2015', []),
  McuEntry(53, "Agents of S.H.I.E.L.D. – saison 2", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(54, "WHIH Newsfront – épisodes 1 à 5 (web-série) · YouTube", 'x', "", "", '', []),
  McuEntry(55, "Ant-Man", 'm', "Ant-Man", "Ant-Man", '2015', []),
  McuEntry(56, "Votre fidèle serviteur Spider-Man – saison 1 (série animée)", 's', "Votre fidèle serviteur Spider-Man", "Your Friendly Neighborhood Spider-Man", '2025', []),
  McuEntry(57, "Agents of S.H.I.E.L.D. – saison 3, épisodes 1 à 19", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(58, "The Punisher – saison 1", 's', "The Punisher", "Marvel's The Punisher", '2017', []),
  McuEntry(59, "Daredevil – saison 2", 's', "Daredevil", "Marvel's Daredevil", '2015', []),
  McuEntry(60, "Luke Cage – saison 1", 's', "Luke Cage", "Marvel's Luke Cage", '2016', []),
  McuEntry(61, "Iron Fist – saison 1", 's', "Iron Fist", "Marvel's Iron Fist", '2017', []),
  McuEntry(62, "The Defenders", 's', "The Defenders", "Marvel's The Defenders", '2017', []),
  McuEntry(63, "Cloak & Dagger – saison 1", 's', "Cloak & Dagger", "Marvel's Cloak & Dagger", '2018', []),
  McuEntry(64, "WHIH Newsfront – épisodes 6 à 10 · YouTube", 'x', "", "", '', []),
  McuEntry(65, "Captain America : Civil War", 'm', "Captain America : Civil War", "Captain America: Civil War", '2016', []),
  McuEntry(66, "Team Thor – partie 1 (court-métrage)", 'x', "", "", '', []),
  McuEntry(67, "Black Widow", 'm', "Black Widow", "Black Widow", '2021', []),
  McuEntry(68, "Black Panther", 'm', "Black Panther", "Black Panther", '2018', []),
  McuEntry(69, "Spider-Man : Homecoming (et ses petites pubs : Audi Driver Test, la finale NBA) · Sony, pubs sur YouTube", 'm', "Spider-Man : Homecoming", "Spider-Man: Homecoming", '2017', []),
  McuEntry(70, "The Punisher – saison 2", 's', "The Punisher", "Marvel's The Punisher", '2017', []),
  McuEntry(71, "Agents of S.H.I.E.L.D. – saison 3, épisodes 20 à 22", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(72, "Agents of S.H.I.E.L.D. – saison 4, épisodes 1 à 8", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(73, "Agents of S.H.I.E.L.D. : Slingshot (web-série)", 'x', "", "", '', []),
  McuEntry(74, "Agents of S.H.I.E.L.D. – saison 4, épisodes 9 à 22", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(75, "Doctor Strange", 'm', "Doctor Strange", "Doctor Strange", '2016', []),
  McuEntry(76, "Team Thor – partie 2 (court-métrage)", 'x', "", "", '', []),
  McuEntry(77, "Inhumans – saison 1", 's', "Inhumans", "Marvel's Inhumans", '2017', []),
  McuEntry(78, "Jessica Jones – saison 2", 's', "Jessica Jones", "Marvel's Jessica Jones", '2015', []),
  McuEntry(79, "Luke Cage – saison 2", 's', "Luke Cage", "Marvel's Luke Cage", '2016', []),
  McuEntry(80, "Iron Fist – saison 2", 's', "Iron Fist", "Marvel's Iron Fist", '2017', []),
  McuEntry(81, "Daredevil – saison 3", 's', "Daredevil", "Marvel's Daredevil", '2015', []),
  McuEntry(82, "Agents of S.H.I.E.L.D. – saison 5, épisodes 1 à 18", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(83, "Runaways – saisons 1 et 2", 's', "Runaways", "Marvel's Runaways", '2017', []),
  McuEntry(84, "Cloak & Dagger – saison 2", 's', "Cloak & Dagger", "Marvel's Cloak & Dagger", '2018', []),
  McuEntry(85, "Jessica Jones – saison 3", 's', "Jessica Jones", "Marvel's Jessica Jones", '2015', []),
  McuEntry(86, "Runaways – saison 3, épisodes 1 à 9", 's', "Runaways", "Marvel's Runaways", '2017', []),
  McuEntry(87, "Thor : Ragnarok", 'm', "Thor : Ragnarok", "Thor: Ragnarok", '2017', []),
  McuEntry(88, "Team Darryl (court-métrage)", 'x', "", "", '', []),
  McuEntry(89, "Marvel Zombies – saison 1 (série animée)", 's', "Marvel Zombies", "Marvel Zombies", '2025', []),
  McuEntry(90, "Agents of S.H.I.E.L.D. – saison 5, épisodes 19 à 22", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(91, "Deadpool 2 – bonus", 'm', "Deadpool 2", "Deadpool 2", '2018', [], bonus: true),
  McuEntry(92, "Agents of S.H.I.E.L.D. – saisons 6 et 7", 's', "Marvel : Les Agents du S.H.I.E.L.D.", "Agents of S.H.I.E.L.D.", '2013', ["Marvel's Agents of S.H.I.E.L.D.", "Les Agents du S.H.I.E.L.D."]),
  McuEntry(93, "Helstrom – saison 1", 's', "Helstrom", "Helstrom", '2020', []),
  McuEntry(94, "Runaways – saison 3, épisode 10", 's', "Runaways", "Marvel's Runaways", '2017', []),
  McuEntry(95, "Ant-Man et la Guêpe", 'm', "Ant-Man et la Guêpe", "Ant-Man and the Wasp", '2018', []),
  McuEntry(96, "Avengers : Infinity War", 'm', "Avengers : Infinity War", "Avengers: Infinity War", '2018', []),
  McuEntry(97, "Avengers : Endgame", 'm', "Avengers : Endgame", "Avengers: Endgame", '2019', []),
  McuEntry(98, "WandaVision", 's', "WandaVision", "WandaVision", '2021', []),
  McuEntry(99, "Falcon et le Soldat de l’hiver", 's', "Falcon et le Soldat de l'hiver", "The Falcon and the Winter Soldier", '2021', []),
  McuEntry(100, "Peter’s To-Do List (court-métrage)", 'x', "", "", '', []),
  McuEntry(101, "Spider-Man : Far From Home · Sony", 'm', "Spider-Man : Far From Home", "Spider-Man: Far From Home", '2019', []),
  McuEntry(102, "Venom – bonus · Sony", 'm', "Venom", "Venom", '2018', [], bonus: true),
  McuEntry(103, "Venom : Let There Be Carnage – bonus · Sony", 'm', "Venom : Let There Be Carnage", "Venom: Let There Be Carnage", '2021', [], bonus: true),
  McuEntry(104, "The Daily Bugle (web-série) · YouTube", 'x', "", "", '', []),
  McuEntry(105, "Spider-Man : No Way Home · Sony", 'm', "Spider-Man : No Way Home", "Spider-Man: No Way Home", '2021', []),
  McuEntry(106, "Spider-Man : New Generation (Into the Spider-Verse) – bonus · Sony", 'm', "Spider-Man : New Generation", "Spider-Man: Into the Spider-Verse", '2018', [], bonus: true),
  McuEntry(107, "Shang-Chi et la Légende des Dix Anneaux", 'm', "Shang-Chi et la Légende des Dix Anneaux", "Shang-Chi and the Legend of the Ten Rings", '2021', []),
  McuEntry(108, "Loki – saisons 1 et 2", 's', "Loki", "Loki", '2021', []),
  McuEntry(109, "What If…? – saisons 1, 2 et 3 (d’un bloc, d’après la vidéo)", 's', "What If...?", "What If...?", '2021', ["What If…?"]),
  McuEntry(110, "Les Éternels", 'm', "Les Éternels", "Eternals", '2021', []),
  McuEntry(111, "Morbius – bonus · Sony", 'm', "Morbius", "Morbius", '2022', [], bonus: true),
  McuEntry(112, "Kraven the Hunter – bonus · Sony", 'm', "Kraven the Hunter", "Kraven the Hunter", '2024', [], bonus: true),
  McuEntry(113, "Hawkeye", 's', "Hawkeye", "Hawkeye", '2021', []),
  McuEntry(114, "Moon Knight", 's', "Moon Knight", "Moon Knight", '2022', []),
  McuEntry(115, "Venom : The Last Dance – bonus · Sony", 'm', "Venom : The Last Dance", "Venom: The Last Dance", '2024', [], bonus: true),
  McuEntry(116, "Doctor Strange in the Multiverse of Madness", 'm', "Doctor Strange in the Multiverse of Madness", "Doctor Strange in the Multiverse of Madness", '2022', []),
  McuEntry(117, "Les 4 Fantastiques : Premiers pas", 'm', "Les 4 Fantastiques : Premiers pas", "The Fantastic Four: First Steps", '2025', []),
  McuEntry(118, "Thor : Love and Thunder", 'm', "Thor : Love and Thunder", "Thor: Love and Thunder", '2022', []),
  McuEntry(119, "Spider-Man : Across the Spider-Verse – bonus · Sony", 'm', "Spider-Man : Across the Spider-Verse", "Spider-Man: Across the Spider-Verse", '2023', [], bonus: true),
  McuEntry(120, "Black Panther : Wakanda Forever", 'm', "Black Panther : Wakanda Forever", "Black Panther: Wakanda Forever", '2022', []),
  McuEntry(121, "Echo", 's', "Echo", "Echo", '2024', []),
  McuEntry(122, "She-Hulk : Avocate", 's', "She-Hulk : Avocate", "She-Hulk: Attorney at Law", '2022', []),
  McuEntry(123, "Ms. Marvel", 's', "Miss Marvel", "Ms. Marvel", '2022', []),
  McuEntry(124, "Ironheart", 's', "Ironheart", "Ironheart", '2025', []),
  McuEntry(125, "Les Gardiens de la Galaxie : Joyeuses fêtes (spécial)", 'm', "Les Gardiens de la Galaxie : Joyeuses fêtes", "The Guardians of the Galaxy Holiday Special", '2022', []),
  McuEntry(126, "Les Gardiens de la Galaxie Vol. 3", 'm', "Les Gardiens de la Galaxie Vol. 3", "Guardians of the Galaxy Vol. 3", '2023', []),
  McuEntry(127, "Secret Invasion", 's', "Secret Invasion", "Secret Invasion", '2023', []),
  McuEntry(128, "Ant-Man et la Guêpe : Quantumania", 'm', "Ant-Man et la Guêpe : Quantumania", "Ant-Man and the Wasp: Quantumania", '2023', []),
  McuEntry(129, "M.O.D.O.K. – saison 1 (série animée)", 's', "M.O.D.O.K.", "Marvel's M.O.D.O.K.", '2021', []),
  McuEntry(130, "The Marvels", 'm', "The Marvels", "The Marvels", '2023', []),
  McuEntry(131, "Agatha All Along", 's', "Agatha All Along", "Agatha All Along", '2024', []),
  McuEntry(132, "Daredevil : Born Again – saisons 1 et 2", 's', "Daredevil : Born Again", "Daredevil: Born Again", '2025', []),
  McuEntry(133, "Captain America : Brave New World", 'm', "Captain America : Brave New World", "Captain America: Brave New World", '2025', []),
  McuEntry(134, "Thunderbolts*", 'm', "Thunderbolts*", "Thunderbolts*", '2025', ["Thunderbolts"]),
  McuEntry(135, "Spider-Man : Brand New Day · pas encore en streaming", 'm', "Spider-Man : Brand New Day", "Spider-Man: Brand New Day", '2026', []),
  McuEntry(136, "Moon Girl and Devil Dinosaur – saisons 1 et 2 (série animée)", 's', "Moon Girl et Devil le dinosaure", "Moon Girl and Devil Dinosaur", '2023', []),
  McuEntry(137, "Wonder Man", 's', "Wonder Man", "Wonder Man", '2026', []),
  McuEntry(138, "Werewolf by Night (spécial)", 'm', "Werewolf by Night", "Werewolf by Night", '2022', ["Le Loup-garou de la nuit"]),
  McuEntry(139, "Logan – bonus", 'm', "Logan", "Logan", '2017', [], bonus: true),
  McuEntry(140, "Deadpool & Wolverine", 'm', "Deadpool & Wolverine", "Deadpool & Wolverine", '2024', []),
  McuEntry(141, "Avengers : Doomsday – au cinéma depuis le 18 décembre 2026, à voir après tout le reste", 'm', "Avengers : Doomsday", "Avengers: Doomsday", '2026', []),
];

/// Ce titre, retrouvé dans ton catalogue (film ou série), ou rien.
class McuMatch {
  final McuEntry entry;
  final Movie? movie;
  final Series? series;
  const McuMatch(this.entry, {this.movie, this.series});
  bool get found => movie != null || series != null;
}

class Mcu {
  static int _version = -1;
  static List<McuMatch> _list = [];

  /// Les titres de la liste avec, pour chacun, le film ou la série de ton serveur.
  static Future<List<McuMatch>> matches() async {
    final s = AppState.I;
    if (_version == s.catalogVersion && _list.isNotEmpty) return _list;
    await TitleIndex.ensure();
    final out = <McuMatch>[];
    for (final e in mcuOrder) {
      Movie? m;
      Series? x;
      if (e.kind != 'x') {
        for (final t in [TmdbItem(0, e.fr, e.en, e.year), for (final a in e.aliases) TmdbItem(0, a, e.en, e.year)]) {
          if (e.kind == 'm') {
            final c = TitleIndex.movie(t, strict: true);
            if (m == null && c != null && _yearOk(c.name, e.year)) m = c;
          } else {
            final c = TitleIndex.series(t, strict: true);
            if (x == null && c != null && _yearOk(c.name, e.year)) x = c;
          }
        }
      }
      out.add(McuMatch(e, movie: m, series: x));
    }
    _version = s.catalogVersion;
    return _list = out;
  }

  /// Refuse un remake : si le nom sur le serveur porte une autre année (« Les 4 Fantastiques (2015) »
  /// pour celui de 2005), ce n'est pas le bon titre.
  static bool _yearOk(String name, String year) {
    if (year.isEmpty) return true;
    final ys = RegExp(r'\b(19|20)\d{2}\b').allMatches(name).map((m) => int.parse(m.group(0)!)).toList();
    if (ys.isEmpty) return true;
    final y = int.parse(year);
    return ys.any((v) => (v - y).abs() <= 1);
  }

  static int get foundCount => _list.where((e) => e.found).length;
}
