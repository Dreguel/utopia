import 'app_state.dart';
import 'matches.dart';
import 'models.dart';

/// Une équipe, un sportif ou une compétition qu'on peut suivre.
class Team {
  final String key, sport, kind, name, flag;

  /// Façons dont le guide l'écrit. « * » devant : assez rare pour être reconnue au milieu d'un nom plus long.
  final List<String> _as;
  Team._(this.sport, this.kind, this.name, this.flag, this._as, {bool own = false}) : key = 'team:$sport.$kind.${own ? '+$name' : Teams.norm(name).replaceAll(' ', '-')}';

  late final Set<String> _exact = {Teams.norm(name), for (final a in _as) Teams.norm(a.replaceFirst('*', ''))}..remove('');
  late final List<String> _inside = [for (final a in _as) if (a.startsWith('*')) Teams.norm(a.substring(1))];

  bool get mine => key.contains('.+');

  /// Les pages d'un sportif ou d'une course : il suffit que le programme en parle.
  bool get person => kind != 'club' && kind != 'sel';

  static final _other = RegExp(r'\b(u ?1[5-9]|u ?2[0-3]|espoirs|feminin\w*|femenin\w*|femmes|dames|women|f|b|ii|reserve|junior\w*|juvenil|sub ?\d\d)\b');

  /// L'équipe s'appelle-t-elle ainsi dans le guide ? Les jeunes et les équipes féminines sont à part.
  bool named(String team) {
    final t = Teams.norm(team);
    if (t.isEmpty) return false;
    if (_exact.contains(t)) return true;
    if (_other.hasMatch(t)) return false;
    return _inside.any((a) => ' $t '.contains(' $a '));
  }

  /// Le texte d'un programme parle-t-il de lui ?
  bool mentioned(String text) {
    final t = ' ${Teams.norm(text)} ';
    return _inside.any((a) => t.contains(' $a ')) || _exact.any((a) => a.length > 3 && t.contains(' $a '));
  }
}

class SportKind {
  final String id, title;
  final List<(String, List<Team>)> groups;
  const SportKind(this.id, this.title, this.groups);
}

class Sport {
  final String id, name, emoji;
  final List<SportKind> kinds;
  const Sport(this.id, this.name, this.emoji, this.kinds);
}

/// Les équipes suivies par le profil. Elles sont rangées avec ses favoris : elles se synchronisent avec le reste.
class Teams {
  static final _strip = RegExp(r'[^a-z0-9]+');
  static final _noise = RegExp(r'\b(fc|cf|sc|afc|sl|cd|club|de|do|da|du|des|la|le|les|l|the|of)\b');
  static final _initials = RegExp(r'(?<=\b[a-z]) (?=[a-z]\b)'); // « F.C. » → « fc »
  static final _spaces = RegExp(r'\s+');
  static String norm(String s) => fold(s).replaceAll(_strip, ' ').replaceAll(_initials, '').replaceAll(_noise, ' ').replaceAll(_spaces, ' ').trim();

  /// Sport d'un programme, ou rien si le guide ne le dit pas. Le foot en dernier : « Ligue des champions » existe au hand.
  static final _which = <(String, RegExp)>[
    ('hand', RegExp(r'\bhand|starligue|\behf\b|andebol')),
    ('basket', RegExp(r'basket|\bnba\b|\bwnba\b|euroleague|betclic elite|\bacb\b')),
    ('rugby', RegExp(r'rugby|top ?14|pro ?d2|six nations|champions cup|super rugby')),
    ('tennis', RegExp(r'tennis|\batp\b|\bwta\b|roland.garros|wimbledon|coupe davis|us open|open d.australie')),
    ('f1', RegExp(r'\bf1\b|formul[ea] ?(1|un|one)\b|grand prix de f1')),
    ('moto', RegExp(r'moto ?gp|moto ?[23]\b|superbike|\bmoto\b')),
    ('velo', RegExp(r'cyclis|tour de france|\bgiro\b|\bvuelta\b|paris.roubaix|\bvelo\b')),
    ('combat', RegExp(r'\bufc\b|\bmma\b|\bboxe\b|boxing|\bboxeo?\b|bellator|\bpfl\b|\bkickboxing')),
    ('foot', RegExp(r'foot(?!ball americain)|futebol|futbol|ligue ?[12]\b|\bliga\b|premier league|serie a|bundesliga|champions league|ligue des champions|europa|\bcopa\b|coupe du monde|\beuro 20|nations league|ligue des nations|eredivisie|\bldc\b|\bl1\b|taca')),
  ];
  static String sportOf(String text) {
    final t = fold(text);
    for (final (id, r) in _which) {
      if (r.hasMatch(t)) return id;
    }
    return '';
  }

  // ---------------- Le catalogue ----------------
  // « Nom=autre façon,*façon reconnue partout » ; un drapeau devant pour les sélections et les sportifs.
  static List<Team> _l(String sport, String kind, String s) => [
        for (final x in s.split(';').map((x) => x.trim()).where((x) => x.isNotEmpty))
          () {
            final p = x.split('='), m = RegExp(r'^([^\w\sÀ-ÿ]+)\s+').firstMatch(p[0]);
            return Team._(sport, kind, p[0].substring(m?.end ?? 0).trim(), m?[1] ?? '', p.length > 1 ? p[1].split(',') : const []);
          }(),
      ];

  static final all = <Sport>[
    Sport('foot', 'Football', '⚽', [
      SportKind('club', 'Clubs', [
        ('France', _l('foot', 'club', 'Paris Saint-Germain=PSG,Paris SG,Paris-SG,*Saint-Germain;Marseille=OM,*Marseille;Lyon=OL,Olympique Lyonnais,*Lyonnais;Monaco=AS Monaco,ASM;Lille=LOSC,Lille OSC,*LOSC;Lens=RC Lens;Nice=OGC Nice;Rennes=Stade Rennais,*Rennais;Strasbourg=RC Strasbourg,Racing Strasbourg,RCSA;Nantes=FC Nantes;Paris FC=PFC;Toulouse=TFC,Toulouse FC;Brest=Stade Brestois,*Brestois;Lorient=FC Lorient;Auxerre=AJ Auxerre,AJA;Angers=Angers SCO;Le Havre=HAC,Havre AC;Metz=FC Metz;Saint-Étienne=ASSE,AS Saint-Étienne,St Etienne;Bordeaux=Girondins,*Girondins;Montpellier=MHSC,Montpellier HSC;Reims=Stade de Reims;Guingamp=EA Guingamp;Caen=SM Caen;Bastia=SC Bastia;Le Mans=Le Mans FC;Troyes=ESTAC')),
        ('Portugal', _l('foot', 'club', 'Benfica=*Benfica,SLB;Porto=FC Porto,FCP;Sporting=Sporting CP,Sporting Portugal,Sporting Lisbonne,Sporting Lisbon,Sporting Clube Portugal,SCP;Braga=Sporting Braga,SC Braga,Sp Braga;Vitória Guimarães=*Guimaraes,V Guimaraes,Vitoria SC;Boavista=*Boavista;Famalicão=*Famalicao;Rio Ave=*Rio Ave;Gil Vicente=*Gil Vicente;Marítimo=*Maritimo;Casa Pia=*Casa Pia;Moreirense=*Moreirense;Estoril=*Estoril;Santa Clara=*Santa Clara;Académica=*Academica;Chaves=*Desportivo Chaves')),
        ('Espagne', _l('foot', 'club', 'Real Madrid=*Real Madrid,R Madrid;Barcelone=*Barcelona,Barça,Barca,FC Barcelone;Atlético Madrid=*Atletico Madrid,Atletico,Atl Madrid,Atleti;Séville=Sevilla,Seville FC;Betis=*Betis;Real Sociedad=*Real Sociedad;Athletic Bilbao=*Athletic Bilbao,Athletic,Bilbao;Villarreal=*Villarreal;Valence=Valencia;Gérone=Girona;Celta Vigo=*Celta;Majorque=Mallorca')),
        ('Angleterre', _l('foot', 'club', 'Manchester City=*Manchester City,Man City,City;Manchester United=*Manchester United,Man United,Man Utd,*Manchester Utd;Liverpool=*Liverpool;Arsenal=*Arsenal;Chelsea=*Chelsea;Tottenham=*Tottenham,Spurs;Newcastle=*Newcastle;Aston Villa=*Aston Villa;West Ham=*West Ham;Everton=*Everton;Brighton=*Brighton;Nottingham Forest=*Nottingham,Nottm Forest;Crystal Palace=*Crystal Palace;Wolverhampton=*Wolves,*Wolverhampton;Leeds=*Leeds;Fulham=*Fulham;Brentford=*Brentford;Bournemouth=*Bournemouth')),
        ('Italie', _l('foot', 'club', 'Juventus=*Juventus,Juve;Inter Milan=Inter,*Internazionale,*Inter Milan;AC Milan=Milan,Milan AC,*Milan AC;Naples=*Napoli;AS Rome=Roma,Rome,AS Roma;Lazio=*Lazio;Atalanta=*Atalanta;Fiorentina=*Fiorentina;Bologne=Bologna;Torino=Turin')),
        ('Allemagne', _l('foot', 'club', 'Bayern Munich=*Bayern;Borussia Dortmund=*Dortmund,BVB;Bayer Leverkusen=*Leverkusen;RB Leipzig=*Leipzig;Eintracht Francfort=*Francfort,*Frankfurt;Stuttgart=*Stuttgart;Mönchengladbach=*Monchengladbach,*Gladbach;Schalke 04=*Schalke;Hambourg=Hambourg SV,Hamburg,HSV')),
        ('Ailleurs', _l('foot', 'club', 'Ajax=*Ajax;PSV Eindhoven=*PSV;Feyenoord=*Feyenoord;Celtic=*Celtic;Rangers=Glasgow Rangers;Galatasaray=*Galatasaray;Fenerbahçe=*Fenerbahce;Besiktas=*Besiktas;Club Bruges=Bruges,Brugge,*Club Brugge;Anderlecht=*Anderlecht;Olympiakos=*Olympiakos,*Olympiacos;Inter Miami=*Inter Miami;Al-Nassr=*Al Nassr,*Al Nasr;Al-Hilal=*Al Hilal;Flamengo=*Flamengo;Palmeiras=*Palmeiras;Corinthians=*Corinthians;Santos=Santos FC;São Paulo=;Boca Juniors=*Boca Juniors,Boca;River Plate=*River Plate;Wydad=*Wydad;Raja=*Raja;Al Ahly=*Al Ahly;Espérance de Tunis=*Esperance;Petro de Luanda=*Petro Luanda,Petro;Primeiro de Agosto=*Primeiro Agosto,1 Agosto')),
      ]),
      SportKind('sel', 'Sélections', [
        ('Europe', _l('foot', 'sel', '🇫🇷 France=;🇵🇹 Portugal=;🇪🇸 Espagne=Espanha,España,Spain;🏴󠁧󠁢󠁥󠁮󠁧󠁿 Angleterre=Inglaterra,England;🇮🇹 Italie=Italia,Italy;🇩🇪 Allemagne=Alemanha,Alemania,Germany;🇧🇪 Belgique=Belgica,Belgium;🇳🇱 Pays-Bas=Paises Baixos,Holanda,Netherlands,Hollande;🇭🇷 Croatie=Croacia,Croatia;🇨🇭 Suisse=Suica,Suiza,Switzerland;🇦🇹 Autriche=Austria;🇩🇰 Danemark=Dinamarca,Denmark;🇸🇪 Suède=Suecia,Sweden;🇳🇴 Norvège=Noruega,Norway;🇵🇱 Pologne=Polonia,Poland;🇹🇷 Turquie=Turquia,Turkey,Turkiye;🇷🇸 Serbie=Servia,Serbia;🇺🇦 Ukraine=Ucrania;🏴󠁧󠁢󠁳󠁣󠁴󠁿 Écosse=Escocia,Scotland;🏴󠁧󠁢󠁷󠁬󠁳󠁿 Pays de Galles=Pais Gales,Wales;🇮🇪 Irlande=Irlanda,Ireland,Republique Irlande;🇬🇷 Grèce=Grecia,Greece;🇨🇿 Tchéquie=Republique tcheque,Chequia;🇭🇺 Hongrie=Hungria,Hungary;🇷🇴 Roumanie=Romenia,Rumania,Romania;🇱🇺 Luxembourg=Luxemburgo')),
        ('Afrique', _l('foot', 'sel', '🇲🇦 Maroc=Marrocos,Marruecos,Morocco;🇩🇿 Algérie=Argelia,Algeria;🇹🇳 Tunisie=Tunisia,Tunez;🇸🇳 Sénégal=;🇨🇮 Côte d’Ivoire=Costa Marfim,Costa Marfil,Ivory Coast,Cote Ivoire;🇨🇲 Cameroun=Camaroes,Camerun,Cameroon;🇳🇬 Nigeria=;🇬🇭 Ghana=;🇲🇱 Mali=;🇪🇬 Égypte=Egito,Egipto,Egypt;🇨🇩 RD Congo=Congo RD,RDC,R D Congo;🇦🇴 Angola=;🇨🇻 Cap-Vert=Cabo Verde,Cape Verde;🇲🇿 Mozambique=Mocambique;🇬🇼 Guinée-Bissau=Guine Bissau;🇬🇳 Guinée=Guinea;🇿🇦 Afrique du Sud=Africa Sul,South Africa')),
        ('Amérique et Asie', _l('foot', 'sel', '🇧🇷 Brésil=Brasil,Brazil;🇦🇷 Argentine=Argentina;🇺🇾 Uruguay=Uruguai;🇨🇴 Colombie=Colombia;🇨🇱 Chili=Chile;🇲🇽 Mexique=Mexico;🇺🇸 États-Unis=USA,Estados Unidos,EUA,United States;🇨🇦 Canada=;🇯🇵 Japon=Japao,Japan;🇰🇷 Corée du Sud=Coreia Sul,South Korea;🇸🇦 Arabie saoudite=Arabia Saudita,Saudi Arabia;🇦🇺 Australie=Australia')),
        ('Femmes', _l('foot', 'sel', '🇫🇷 France féminine=France F,France (F),France Femmes,France Dames,France feminines;🇵🇹 Portugal féminin=Portugal F,Portugal (F),Portugal feminino,Portugal Femmes;🇪🇸 Espagne féminine=Espagne F,Espagne (F),Espagne Femmes;🏴󠁧󠁢󠁥󠁮󠁧󠁿 Angleterre féminine=Angleterre F,Angleterre (F),Angleterre Femmes')),
      ]),
    ]),
    Sport('rugby', 'Rugby', '🏉', [
      SportKind('club', 'Clubs', [
        ('Top 14 et Pro D2', _l('rugby', 'club', 'Toulouse=Stade Toulousain,*Toulousain;Bordeaux-Bègles=UBB,Bordeaux,Union Bordeaux Begles,*Bordeaux Begles;La Rochelle=Stade Rochelais,*Rochelais,*Rochelle;Toulon=RCT,RC Toulon;Clermont=ASM,ASM Clermont,*Clermont;Racing 92=*Racing 92,Racing;Stade Français=*Stade Francais,Stade Francais Paris;Castres=Castres Olympique;Bayonne=Aviron Bayonnais,*Bayonnais;Pau=Section Paloise,*Paloise;Lyon=LOU,LOU Rugby;Montpellier=MHR;Perpignan=USAP,*USAP;Montauban=US Montauban;Biarritz=*Biarritz;Grenoble=FC Grenoble;Brive=CA Brive;Vannes=RC Vannes;Agen=SU Agen;Béziers=AS Beziers;Dax=US Dax;Oyonnax=USON')),
        ('Europe', _l('rugby', 'club', 'Leinster=*Leinster;Munster=*Munster;Ulster=*Ulster;Saracens=*Saracens;Bath=*Bath;Northampton=*Northampton;Leicester=Leicester Tigers;Harlequins=*Harlequins;Glasgow=Glasgow Warriors')),
      ]),
      SportKind('sel', 'Sélections', [
        ('Toutes', _l('rugby', 'sel', '🇫🇷 France=XV France,France XV;🇵🇹 Portugal=;🏴󠁧󠁢󠁥󠁮󠁧󠁿 Angleterre=England;🇮🇪 Irlande=Ireland;🏴󠁧󠁢󠁳󠁣󠁴󠁿 Écosse=Scotland;🏴󠁧󠁢󠁷󠁬󠁳󠁿 Pays de Galles=Galles,Wales;🇮🇹 Italie=Italy,Italia;🇳🇿 Nouvelle-Zélande=New Zealand,All Blacks;🇿🇦 Afrique du Sud=South Africa,Springboks;🇦🇺 Australie=Australia,Wallabies;🇦🇷 Argentine=Argentina,Pumas;🇫🇯 Fidji=Fiji;🇯🇵 Japon=Japan;🇬🇪 Géorgie=Georgia;🇫🇷 France féminine=France F,France (F),France Femmes')),
      ]),
    ]),
    Sport('basket', 'Basket', '🏀', [
      SportKind('club', 'Clubs', [
        ('NBA', _l('basket', 'club', 'San Antonio Spurs=*Spurs,*San Antonio;Los Angeles Lakers=*Lakers;Los Angeles Clippers=*Clippers;Golden State Warriors=*Golden State,Warriors;Boston Celtics=*Celtics,Boston;Miami Heat=*Miami;New York Knicks=*Knicks,New York;Brooklyn Nets=*Nets,Brooklyn;Chicago Bulls=*Bulls,Chicago;Cleveland Cavaliers=*Cavaliers,Cleveland;Milwaukee Bucks=*Bucks,Milwaukee;Philadelphia 76ers=*76ers,*Sixers,Philadelphie,Philadelphia;Oklahoma City Thunder=*Thunder,*Oklahoma City;Denver Nuggets=*Nuggets,Denver;Dallas Mavericks=*Mavericks,Dallas;Houston Rockets=*Rockets,Houston;Phoenix Suns=*Suns,Phoenix;Minnesota Timberwolves=*Timberwolves,*Wolves,Minnesota;Memphis Grizzlies=*Grizzlies,Memphis;New Orleans Pelicans=*Pelicans;Portland Trail Blazers=*Blazers,Portland;Sacramento Kings=*Kings,Sacramento;Utah Jazz=*Jazz,Utah;Atlanta Hawks=*Hawks,Atlanta;Charlotte Hornets=*Hornets,Charlotte;Detroit Pistons=*Pistons,Detroit;Indiana Pacers=*Pacers,Indiana;Orlando Magic=*Magic,Orlando;Toronto Raptors=*Raptors,Toronto;Washington Wizards=*Wizards,Washington')),
        ('France', _l('basket', 'club', 'Monaco=AS Monaco;Asvel=*Asvel,Lyon Villeurbanne,Villeurbanne;Paris Basketball=Paris,Paris Basket;Bourg-en-Bresse=JL Bourg,*Bourg;Cholet=Cholet Basket;Strasbourg=SIG,SIG Strasbourg;Dijon=JDA Dijon;Nanterre=Nanterre 92;Le Mans=MSB,Le Mans Sarthe;Limoges=Limoges CSP,CSP Limoges;Nancy=SLUC,SLUC Nancy;Boulazac=*Boulazac')),
        ('Europe', _l('basket', 'club', 'Real Madrid=*Real Madrid;Barcelone=*Barcelona,Barça;Olympiakos=*Olympiakos,*Olympiacos;Panathinaïkos=*Panathinaikos;Fenerbahçe=*Fenerbahce;Benfica=*Benfica;Porto=FC Porto;Sporting=Sporting CP')),
      ]),
      SportKind('sel', 'Sélections', [
        ('Toutes', _l('basket', 'sel', '🇫🇷 France=;🇵🇹 Portugal=;🇪🇸 Espagne=Spain,España;🇺🇸 États-Unis=USA,Team USA,United States;🇷🇸 Serbie=Serbia;🇬🇷 Grèce=Greece;🇩🇪 Allemagne=Germany;🇸🇮 Slovénie=Slovenia;🇮🇹 Italie=Italy;🇱🇹 Lituanie=Lithuania;🇫🇷 France féminine=France F,France (F),France Femmes')),
      ]),
    ]),
    Sport('hand', 'Handball', '🤾', [
      SportKind('club', 'Clubs', [
        ('France', _l('hand', 'club', 'Paris Saint-Germain=PSG,Paris SG,PSG Handball,Paris;Montpellier=MHB;Nantes=HBC Nantes,*HBC Nantes;Nîmes=USAM,USAM Nimes;Toulouse=Fenix Toulouse,*Fenix;Chambéry=*Chambery;Saint-Raphaël=*Saint Raphael;Dunkerque=USDK;Limoges=;Metz=Metz Handball;Brest=Brest Bretagne')),
        ('Europe', _l('hand', 'club', 'Barcelone=*Barcelona,Barça;Kiel=THW Kiel;Magdebourg=*Magdeburg;Veszprém=*Veszprem;Kielce=*Kielce;Sporting=Sporting CP;Benfica=*Benfica;Porto=FC Porto')),
      ]),
      SportKind('sel', 'Sélections', [
        ('Toutes', _l('hand', 'sel', '🇫🇷 France=;🇵🇹 Portugal=;🇩🇰 Danemark=Denmark,Dinamarca;🇪🇸 Espagne=Spain;🇩🇪 Allemagne=Germany;🇳🇴 Norvège=Norway;🇸🇪 Suède=Sweden;🇭🇷 Croatie=Croatia;🇭🇺 Hongrie=Hungary;🇫🇷 France féminine=France F,France (F),France Femmes')),
      ]),
    ]),
    Sport('tennis', 'Tennis', '🎾', [
      SportKind('joueur', 'Joueurs', [
        ('Hommes', _l('tennis', 'joueur', '🇪🇸 Carlos Alcaraz=*Alcaraz;🇮🇹 Jannik Sinner=*Sinner;🇷🇸 Novak Djokovic=*Djokovic;🇩🇪 Alexander Zverev=*Zverev;🇷🇺 Daniil Medvedev=*Medvedev;🇺🇸 Taylor Fritz=*Fritz;🇺🇸 Ben Shelton=*Shelton;🇬🇧 Jack Draper=*Draper;🇩🇰 Holger Rune=*Rune;🇬🇷 Stefanos Tsitsipas=*Tsitsipas;🇮🇹 Lorenzo Musetti=*Musetti;🇫🇷 Arthur Fils=*Arthur Fils,A Fils;🇫🇷 Ugo Humbert=*Humbert;🇫🇷 Giovanni Mpetshi Perricard=*Mpetshi Perricard;🇫🇷 Corentin Moutet=*Moutet;🇫🇷 Arthur Rinderknech=*Rinderknech;🇫🇷 Térence Atmane=*Atmane;🇧🇷 João Fonseca=*Joao Fonseca,Fonseca;🇵🇹 Nuno Borges=*Nuno Borges,Borges;🇵🇹 Jaime Faria=*Jaime Faria')),
        ('Femmes', _l('tennis', 'joueur', '🇧🇾 Aryna Sabalenka=*Sabalenka;🇵🇱 Iga Swiatek=*Swiatek;🇺🇸 Coco Gauff=*Gauff;🇰🇿 Elena Rybakina=*Rybakina;🇷🇺 Mirra Andreeva=*Andreeva;🇺🇸 Jessica Pegula=*Pegula;🇺🇸 Madison Keys=*Madison Keys;🇮🇹 Jasmine Paolini=*Paolini;🇯🇵 Naomi Osaka=*Osaka;🇫🇷 Loïs Boisson=*Boisson;🇫🇷 Varvara Gracheva=*Gracheva;🇫🇷 Diane Parry=*Diane Parry,Parry')),
      ]),
      SportKind('comp', 'Tournois', [
        ('Grands tournois', _l('tennis', 'comp', 'Roland-Garros=*Roland Garros;Wimbledon=*Wimbledon;US Open=*US Open;Open d’Australie=*Open d Australie,*Australian Open;Coupe Davis=*Coupe Davis,*Davis Cup;Paris Masters=*Masters Paris,*Rolex Paris')),
      ]),
    ]),
    Sport('f1', 'Formule 1', '🏎️', [
      SportKind('comp', 'Courses', [
        ('Toute la saison', _l('f1', 'comp', 'Tous les Grands Prix=*Grand Prix,*GP,*Formule 1,*F1,*Formula 1')),
      ]),
      SportKind('pilote', 'Pilotes', [
        ('Leurs courses', _l('f1', 'pilote', '🇳🇱 Max Verstappen=*Verstappen;🇬🇧 Lando Norris=*Norris;🇦🇺 Oscar Piastri=*Piastri;🇲🇨 Charles Leclerc=*Leclerc;🇬🇧 Lewis Hamilton=*Hamilton;🇬🇧 George Russell=*Russell;🇮🇹 Kimi Antonelli=*Antonelli;🇪🇸 Fernando Alonso=*Alonso;🇪🇸 Carlos Sainz=*Sainz;🇹🇭 Alexander Albon=*Albon;🇫🇷 Pierre Gasly=*Gasly;🇫🇷 Esteban Ocon=*Ocon;🇫🇷 Isack Hadjar=*Hadjar;🇧🇷 Gabriel Bortoleto=*Bortoleto')),
      ]),
      SportKind('ecurie', 'Écuries', [
        ('Leurs courses', _l('f1', 'ecurie', 'Ferrari=;McLaren=;Mercedes=;Red Bull=;Alpine=;Aston Martin=;Williams=;Audi=;Cadillac=;Haas=;Racing Bulls=')),
      ]),
    ]),
    Sport('moto', 'Moto', '🏍️', [
      SportKind('comp', 'Courses', [
        ('Toute la saison', _l('moto', 'comp', 'Tous les Grands Prix moto=*MotoGP,*Moto GP,*Grand Prix,*GP')),
      ]),
      SportKind('pilote', 'Pilotes', [
        ('Leurs courses', _l('moto', 'pilote', '🇪🇸 Marc Márquez=*Marquez;🇫🇷 Fabio Quartararo=*Quartararo;🇫🇷 Johann Zarco=*Zarco;🇮🇹 Francesco Bagnaia=*Bagnaia;🇪🇸 Jorge Martín=*Jorge Martin;🇪🇸 Pedro Acosta=*Acosta;🇮🇹 Marco Bezzecchi=*Bezzecchi;🇵🇹 Miguel Oliveira=*Miguel Oliveira')),
      ]),
    ]),
    Sport('velo', 'Cyclisme', '🚴', [
      SportKind('comp', 'Courses', [
        ('Courses', _l('velo', 'comp', 'Tour de France=*Tour France;Giro=*Giro,*Tour Italie;Vuelta=*Vuelta,*Tour Espagne;Paris-Roubaix=*Paris Roubaix;Championnats du monde=*Championnats monde,*Mondiaux;Toutes les courses=*Cyclisme,*Ciclismo,*Cycling')),
      ]),
      SportKind('coureur', 'Coureurs', [
        ('Quand le guide les cite', _l('velo', 'coureur', '🇸🇮 Tadej Pogačar=*Pogacar;🇩🇰 Jonas Vingegaard=*Vingegaard;🇧🇪 Remco Evenepoel=*Evenepoel;🇳🇱 Mathieu van der Poel=*Van der Poel;🇧🇪 Wout van Aert=*Van Aert;🇫🇷 Paul Seixas=*Seixas;🇫🇷 Lenny Martinez=*Lenny Martinez;🇫🇷 Kévin Vauquelin=*Vauquelin;🇵🇹 João Almeida=*Joao Almeida')),
      ]),
    ]),
    Sport('combat', 'Combat', '🥊', [
      SportKind('comp', 'Soirées', [
        ('Soirées', _l('combat', 'comp', 'UFC=*UFC;PFL=*PFL;Boxe=*Boxe,*Boxing')),
      ]),
      SportKind('combattant', 'Combattants', [
        ('Quand le guide les cite', _l('combat', 'combattant', '🇫🇷 Ciryl Gane=*Gane;🇫🇷 Benoît Saint Denis=*Saint Denis;🇫🇷 Nassourdine Imavov=*Imavov;🇫🇷 Manon Fiorot=*Fiorot;🇪🇸 Ilia Topuria=*Topuria;🇷🇺 Islam Makhachev=*Makhachev;🇦🇪 Khamzat Chimaev=*Chimaev;🇧🇷 Alex Pereira=*Alex Pereira;🇺🇦 Oleksandr Usyk=*Usyk;🇬🇧 Tyson Fury=*Tyson Fury,Fury;🇬🇧 Anthony Joshua=*Anthony Joshua;🇲🇽 Canelo Álvarez=*Canelo')),
      ]),
    ]),
  ];

  static final Map<String, Team> _byKey = {
    for (final s in all)
      for (final k in s.kinds)
        for (final (_, l) in k.groups)
          for (final t in l) t.key: t,
  };
  static Iterable<String> get keys => _byKey.keys;

  static Sport sport(String id) => all.firstWhere((s) => s.id == id, orElse: () => all.first);

  /// Une équipe ajoutée à la main : reconnue partout où son nom apparaît.
  static Team own(String sport, String kind, String name) => Team._(sport, kind, name, '', ['*$name'], own: true);

  static Team? of(String key) {
    final k = _byKey[key];
    if (k != null) return k;
    final m = RegExp(r'^team:(\w+)\.(\w+)\.\+(.+)$').firstMatch(key);
    return m == null || !all.any((s) => s.id == m[1]) ? null : own(m[1]!, m[2]!, m[3]!);
  }

  static List<Team> get followed => [for (final f in AppState.I.favorites) if (f.startsWith('team:')) of(f)].whereType<Team>().toList();
  static bool get any => AppState.I.favorites.any((f) => f.startsWith('team:'));

  /// Ce match compte-t-il pour lui ? Le sport du guide doit être le bon, quand il le dit.
  static bool wants(Fixture f, List<Team> l) => l.any((t) {
        if (f.sport.isNotEmpty && f.sport != t.sport) return false;
        if (f.solo) return t.person && about(t, f.sport, f.home, f.competition);
        // « France - Espagne (F) » : l'équipe féminine, pas l'autre
        final w = f.women && !t.person && !t.mine ? ' F' : '';
        return t.named('${f.home}$w') || t.named('${f.away}$w') || (t.kind == 'comp' && t.mentioned(f.competition));
      });

  /// Une course ou une soirée sans adversaire. Un pilote ou une écurie : toutes les courses de son sport.
  static bool about(Team t, String sport, String title, String text) => t.person && sport == t.sport && (sport == 'f1' || sport == 'moto' || t.mentioned('$title $text'));
}
