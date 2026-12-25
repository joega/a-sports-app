.pragma library
.import "NhlRadio.js" as Nhl
.import "RaptorsRadio.js" as Raptors
.import "CollegeRadio.js" as College

// Team IDs are canonical score IDs. Flagship matches cannot guarantee carriage.
const teams = {
    "nhl:20": "chqr-am", "nhl:22": "ched-am", "nhl:52": "cjob-am", "nhl:9": "tsn-1200",
    "nhl:23": "ckks-fm", "nhl:25": "ktck-am", "nhl:21": "kkse-fm", "nba:7": "kkse-fm",
    "nba:29": "wmfs-fm", "nhl:14": "whpt-fm", "nba:24": "woai-am", "nba:19": "wygm-am",
    "nhl:12": "wcmc-fm", "nba:25": "wwls-fm", "nhl:68": "kzns-fm", "nba:26": "kzns-fm",
    "nba:23": "khtk-am", "nhl:2": "wrcn-fm", "nhl:24": "ducks-stream", "nhl:28": "sharks-audio",
    "nba:22": "kpoj-am", "nba:3": "wwl-am", "nba:16": "wcco-am",
    "nfl:9": "writ-fm", "nfl:30": "wjxl-am", "nfl:24": "kfi-am", "nfl:18": "wwl-am",
    "nfl:28": "wbig-fm", "mlb:11": "kste-am", "mlb:15": "wcnn-am", "mlb:3": "klaa-am",
    "mlb:7": "kfnz-fm", "mlb:24": "kmox-am", "mlb:29": "kmvp-fm",
    "nfl:2": "wgrf-fm", "nfl:10": "wgfx-fm", "nfl:11": "wibc-hd2", "nfl:12": "kfnz-fm",
    "nfl:13": "krlv-am", "nfl:22": "kmvp-fm", "nfl:29": "wrfx-fm",
    "nba:11": "wibc-hd2", "nba:21": "kmvp-fm", "nba:30": "wfnz-fm",
    "nhl:7": "wgr-am", "nhl:18": "wprt-fm", "nhl:19": "wxos-fm", "nhl:54": "kvgs-fm",
    "mlb:1": "wbal-am", "nfl:33": "wbal-am", "nhl:16": "wgn-am",
    "mlb:8": "wtmj-am", "nba:15": "wtmj-am", "nba:13": "kspn-am", "nfl:14": "kspn-am",
    "college-football:164": "wfan", "mens-college-basketball:164": "wfan",
    "college-football:120": "wtem-am", "mens-college-basketball:120": "wtem-am",
    "nba:14": "wqam-am", "college-football:2390": "wqam-am", "mens-college-basketball:2390": "wqam-am",
    "college-football:38": "koa-am", "mens-college-basketball:38": "koa-am", "mens-college-basketball:46": "wtem-am",
    "mlb:9": "wcco-am", "mlb:28": "wqam-am", "nfl:34": "kilt-am",
    "nba:9": "kgmz-fm", "nhl:13": "wqam-am",
    "mlb:18": "kbme-am", "mlb:26": "knbr-am", "mlb:30": "wdae-fm",
    "nfl:15": "wbgg-fm", "nfl:20": "waxq-fm", "nfl:23": "wdve-fm", "nfl:25": "knbr-am", "nfl:27": "wxtb-fm",
    "nba:10": "kbme-am", "nhl:5": "wxdx-fm",
    "college-football:248": "kprc-am", "mens-college-basketball:248": "kprc-am",
    "college-football:254": "kall-am", "mens-college-basketball:254": "kall-am",
    "mlb:2": "weei-fm", "mlb:4": "wmvp-am", "mlb:5": "wtam-am", "mlb:6": "wxyt-fm", "mlb:10": "wfan", "mlb:12": "kiro-am",
    "mlb:13": "krld-fm", "mlb:14": "sportsnet-590", "mlb:16": "wscr", "mlb:17": "wlw-am", "mlb:19": "klac", "mlb:20": "wjfk-fm",
    "mlb:21": "espn-new-york", "mlb:22": "wip-fm", "mlb:23": "kdka-fm", "mlb:25": "kwfn-fm", "mlb:27": "koa-am",
    "nfl:1": "wzgc-fm", "nfl:3": "wmvp-am", "nfl:4": "wcky-am", "nfl:5": "wkrk-fm", "nfl:6": "krld-fm", "nfl:7": "koa-am", "nfl:8": "wxyt-fm",
    "nfl:16": "kfan", "nfl:17": "wbz-fm", "nfl:19": "wfan", "nfl:21": "wip-fm", "nfl:26": "kiro-am",
    "nba:1": "wzgc-fm", "nba:2": "wbz-fm", "nba:4": "wscr", "nba:5": "wtam-am", "nba:6": "krld-fm",
    "nba:8": "wxyt-fm", "nba:12": "klac", "nba:17": "wfan", "nba:18": "espn-new-york", "nba:20": "wpen-fm",
    "nhl:3": "espn-new-york", "nhl:4": "wpen-fm", "nhl:6": "wbz-fm", "nhl:8": "tsn-690",
    "nhl:15": "wjfk-fm", "nhl:17": "wxyt-fm", "nhl:29": "wbns-fm", "nhl:30": "kfan", "nhl:55": "kjr-fm",
    "usa.1:189": "wbz-fm", "usa.1:9720": "tsn-690", "usa.1:10739": "wpen-fm", "usa.1:18418": "wzgc-fm",
    "usa.1:18267": "wcky-am", "usa.1:22529": "kgb-am",
    "college-football:30": "kspn-am", "college-football:127": "wjr-am",
    "mens-college-basketball:30": "kspn-am", "mens-college-basketball:127": "wjr-am",
    "college-football:21": "kgb-am", "college-football:26": "kabc-am", "college-football:130": "wcsx-fm",
    "college-football:135": "kfan", "college-football:2132": "wlw-am", "college-football:194": "wbns-fm",
    "college-football:221": "kdka-fm", "college-football:259": "wjfk-fm", "college-football:264": "kjr-fm", "college-football:265": "kiro-am",
    "mens-college-basketball:21": "kgb-am", "mens-college-basketball:26": "kabc-am",
    "mens-college-basketball:130": "wcsx-fm", "mens-college-basketball:194": "wbns-fm", "mens-college-basketball:221": "kdka-fm",
    "mens-college-basketball:259": "wjfk-fm", "mens-college-basketball:264": "kjr-am",
    "mens-college-basketball:265": "kiro-am", "mens-college-basketball:2132": "wlw-am"
};

// Match whole call signs and known provider spellings. Never use a city,
// a bare frequency, a TV label or a generic brand like "The Fan".
const aliases = {
    CHQR: "chqr-am", CHQRAM: "chqr-am", "770CHQR": "chqr-am", QRCALGARY770AM: "chqr-am",
    QRCALGARY770: "chqr-am",
    CHED: "ched-am", CHEDAM: "ched-am", "880CHED": "ched-am", CHED880: "ched-am",
    CJOB: "cjob-am", CJOBAM: "cjob-am", "680CJOB": "cjob-am", CJOB680: "cjob-am",
    CFGO: "tsn-1200", CFGOAM: "tsn-1200", TSN1200: "tsn-1200", TSNRADIO1200: "tsn-1200",
    CKKSFM2: "ckks-fm", KISSWESTCOAST: "ckks-fm", KISSWESTCOAST1049: "ckks-fm",
    KTCK: "ktck-am", KTCKAM: "ktck-am", KTCKFM: "ktck-am", "967FM1310AMTHETICKET": "ktck-am",
    THETICKET967FM1310AM: "ktck-am",
    KKSEFM: "kkse-fm", ALTITUDESPORTSRADIO925FM: "kkse-fm", ALTITUDESPORTSRADIO925: "kkse-fm",
    "925FMALTITUDESPORTSRADIO": "kkse-fm",
    WMFSFM: "wmfs-fm", "929FMESPN": "wmfs-fm", "929ESPN": "wmfs-fm",
    WHPT: "whpt-fm", WHPTFM: "whpt-fm", "1025THEBONE": "whpt-fm",
    WOAIAM: "woai-am", "1200WOAI": "woai-am", WOAI1200AM: "woai-am", NEWSRADIO1200WOAI: "woai-am",
    WYGM: "wygm-am", WYGMAM: "wygm-am", "969THEGAME": "wygm-am", "969FMTHEGAME": "wygm-am",
    WCMCFM: "wcmc-fm", "999THEFAN": "wcmc-fm", "999FMTHEFAN": "wcmc-fm",
    WWLSFM: "wwls-fm", WWLS981FMOKC: "wwls-fm", WWLS981FM: "wwls-fm",
    "981THESPORTSANIMAL": "wwls-fm",
    KZNSFM: "kzns-fm", KSL975FM: "kzns-fm", KSLSPORTSZONE975FM: "kzns-fm",
    KSLSPORTSZONE975: "kzns-fm",
    KHTK: "khtk-am", KHTKAM: "khtk-am", SACTOWNSPORTS1140: "khtk-am", "1140AMKHTK": "khtk-am",
    WRCN: "wrcn-fm", WRCNFM: "wrcn-fm", "1039LINEWSRADIO": "wrcn-fm",
    DUCKSSTREAM: "ducks-stream", ANAHEIMDUCKSSTREAM: "ducks-stream",
    SHARKSAUDIONETWORK: "sharks-audio", SANJOSESHARKSAUDIONETWORK: "sharks-audio",
    KPOJ: "kpoj-am", KPOJAM: "kpoj-am", RIPCITYRADIO620: "kpoj-am", "620RIPCITYRADIO": "kpoj-am",
    WRITFM: "writ-fm", WRIT957FM: "writ-fm", "957BIGFM": "writ-fm", "957BIGFMWRIT": "writ-fm",
    WJXL: "wjxl-am", WJXLAM: "wjxl-am", WJXLFM: "wjxl-am", WJXL1010: "wjxl-am",
    WJXLAM1010: "wjxl-am", "1010XL": "wjxl-am", "1010XL925FM": "wjxl-am",
    KFI: "kfi-am", KFIAM: "kfi-am", KFI640: "kfi-am", KFIAM640: "kfi-am", KFI640AM: "kfi-am",
    WWLAM: "wwl-am", WWLFM: "wwl-am", WWLAMFM: "wwl-am", WWL870: "wwl-am", WWL870AM: "wwl-am",
    WWL1053FM: "wwl-am", WWL870AM1053FM: "wwl-am",
    WBIGFM: "wbig-fm", WBIG1003FM: "wbig-fm", BIG100WBIGFM: "wbig-fm",
    KSTE: "kste-am", KSTEAM: "kste-am", KSTE650: "kste-am", KSTE650AM: "kste-am",
    TALK650KSTE: "kste-am", TALK650AMKSTE: "kste-am",
    WCNN: "wcnn-am", WCNNAM: "wcnn-am", WCNN680: "wcnn-am", WCNN680AM: "wcnn-am",
    "680THEFAN": "wcnn-am", "680AM937FMTHEFAN": "wcnn-am",
    KLAA: "klaa-am", KLAAAM: "klaa-am", KLAA830: "klaa-am", KLAA830AM: "klaa-am",
    KLAAAM830: "klaa-am", AM830KLAA: "klaa-am", ANGELSRADIOAM830: "klaa-am",
    KFNZFM: "kfnz-fm", KFNZ965: "kfnz-fm", "965THEFAN": "kfnz-fm",
    KMOX: "kmox-am", KMOXAM: "kmox-am", KMOX1120AM: "kmox-am", KMOX1120AM1041FM: "kmox-am",
    KMVPFM: "kmvp-fm", ARIZONASPORTS987: "kmvp-fm", ARIZONASPORTS987FM: "kmvp-fm", AZSPORTS987FM: "kmvp-fm",
    WGFX: "wgfx-fm", WGFXFM: "wgfx-fm", "1045THEZONE": "wgfx-fm",
    WIBCHD2: "wibc-hd2", "9351075THEFAN": "wibc-hd2", "935FM1075FMTHEFAN": "wibc-hd2",
    KRLV: "krlv-am", KRLVAM: "krlv-am", RAIDERNATIONRADIO920AM: "krlv-am", KRLV920AM: "krlv-am",
    KOMP: "komp-fm", KOMPFM: "komp-fm", KOMP923FM: "komp-fm", KOMP923: "komp-fm",
    WRFX: "wrfx-fm", WRFXFM: "wrfx-fm", "997THEFOX": "wrfx-fm", "997FMTHEFOX": "wrfx-fm",
    WFNZFM: "wfnz-fm", "927FMWFNZ": "wfnz-fm", WFNZ927FM: "wfnz-fm",
    WGRF: "wgrf-fm", WGRFFM: "wgrf-fm", "97ROCKWGRFFM": "wgrf-fm", "97ROCK969FM": "wgrf-fm",
    WGR: "wgr-am", WGRAM: "wgr-am", WGR550: "wgr-am", WGR550AM: "wgr-am", WGRSPORTSRADIO550: "wgr-am",
    WPRTFM: "wprt-fm", "1025THEGAME": "wprt-fm", ESPN1025THEGAME: "wprt-fm",
    WXOS: "wxos-fm", WXOSFM: "wxos-fm", "101ESPN": "wxos-fm", "101ESPN1011FM": "wxos-fm",
    KVGS: "kvgs-fm", KVGSFM: "kvgs-fm", X1079: "kvgs-fm", X1079FM: "kvgs-fm",
    KOAS: "koas-fm", KOASFM: "koas-fm", "1057MAXIMA": "koas-fm",
    KTLKAM: "ktlk-am", KTLK1035FMAM1130: "ktlk-am", KTLK1130AM: "ktlk-am",
    WDCHFM: "wdch-fm", BLOOMBERG991: "wdch-fm", BLOOMBERG991FM: "wdch-fm",
    WBALAM: "wbal-am", WBAL1090: "wbal-am", WBAL1090AM: "wbal-am", WBALNEWSRADIO1090: "wbal-am",
    WIYY: "wiyy-fm", WIYYFM: "wiyy-fm",
    WGNAM: "wgn-am", WGN720: "wgn-am", WGN720AM: "wgn-am", WGNRADIO720: "wgn-am", WGNRADIO: "wgn-am",
    WTMJAM: "wtmj-am", WTMJ620: "wtmj-am", WTMJ620AM: "wtmj-am", "620WTMJ": "wtmj-am",
    WJR: "wjr-am", WJRAM: "wjr-am", WJR760AM: "wjr-am", "760WJR": "wjr-am", "760AMWJR": "wjr-am",
    KSPN: "kspn-am", KSPNAM: "kspn-am", ESPNLA710: "kspn-am", ESPNLA710AM: "kspn-am", "710ESPNLA": "kspn-am",
    WFAN660: "wfan", WFAN660AM: "wfan", WFAN1019FM660AM: "wfan", TEAM980AM: "wtem-am",
    FM1043WQAM: "wqam-am", WQAMFM1043: "wqam-am", TEAM980: "wtem-am", "980THETEAM": "wtem-am",
    "850AMKOA": "koa-am", WEEI937FM: "weei-fm", KNBR1045FM: "knbr-am",
    WCCO: "wcco-am", WCCOAM: "wcco-am", WCCO830: "wcco-am", "830WCCO": "wcco-am",
    WQAM: "wqam-am", WQAMAM: "wqam-am", WQAMFM: "wqam-am", WQAM1043: "wqam-am",
    WQAM1043FM: "wqam-am", "1043WQAM": "wqam-am", "560WQAM": "wqam-am", "560WQAMAM": "wqam-am",
    KILTAM: "kilt-am", KILT610: "kilt-am", SPORTSRADIO610: "kilt-am", "610KILT": "kilt-am",
    KGMZ: "kgmz-fm", KGMZFM: "kgmz-fm", "957THEGAME": "kgmz-fm",
    WTEM: "wtem-am", WTEMAM: "wtem-am", THETEAM980: "wtem-am", THETEAM980AM: "wtem-am",
    KBME: "kbme-am", KBMEAM: "kbme-am", KBME790: "kbme-am", KBME790AM945FMHD2: "kbme-am",
    KTRH: "ktrh-am", KTRHAM: "ktrh-am", KTRH740: "ktrh-am", "740KTRH": "ktrh-am",
    KPRCAM: "kprc-am", KPRCAM950: "kprc-am", "950AMKPRC": "kprc-am", "950KPRC": "kprc-am",
    KNBR: "knbr-am", KNBRAM: "knbr-am", KNBR680: "knbr-am", KNBR680AM: "knbr-am",
    WDAE: "wdae-fm", WDAE957FM: "wdae-fm", WDAE620AM: "wdae-fm", "957WDAE": "wdae-fm",
    WBGGFM: "wbgg-fm", BIG1059FMWBGG: "wbgg-fm", WBGG1059FM: "wbgg-fm",
    WINZ: "winz-am", WINZAM: "winz-am", WINZ940AM: "winz-am", "940WINZ": "winz-am",
    WXTB: "wxtb-fm", WXTBFM: "wxtb-fm", WXTB979FM: "wxtb-fm", WXTB979FM98ROCK: "wxtb-fm",
    WAXQ: "waxq-fm", WAXQFM: "waxq-fm", WAXQFM1043: "waxq-fm", Q1043: "waxq-fm",
    WDVE: "wdve-fm", WDVEFM: "wdve-fm", WDVE1025FM: "wdve-fm", "1025WDVE": "wdve-fm",
    WXDX: "wxdx-fm", WXDXFM: "wxdx-fm", "1059THEX": "wxdx-fm",
    WMMS: "wmms-fm", WMMSFM: "wmms-fm", WMMS1007: "wmms-fm", "1007WMMS": "wmms-fm",
    WEBN: "webn-fm", WEBNFM: "webn-fm", "1027WEBN": "webn-fm", "1027WEBNFM": "webn-fm",
    KALL: "kall-am", KALLAM: "kall-am", ESPN700921: "kall-am", ESPN700921KALL: "kall-am",
    WTAM: "wtam-am", WTAMAM: "wtam-am", WTAM1100: "wtam-am", WTAM1100AM: "wtam-am",
    WLW: "wlw-am", WLWAM: "wlw-am", WLW700: "wlw-am", WLW700AM: "wlw-am", "700WLW": "wlw-am",
    WCKY: "wcky-am", WCKYAM: "wcky-am", "1530WCKY": "wcky-am", ESPN1530: "wcky-am", IHEARTMEDIAESPN1530: "wcky-am",
    WCSX: "wcsx-fm", WCSXFM: "wcsx-fm", "947WCSX": "wcsx-fm", "947WCSXFM": "wcsx-fm",
    KABCAM: "kabc-am", KABCAM790: "kabc-am", "790KABC": "kabc-am", TALKRADIO790KABC: "kabc-am",
    KJRAM: "kjr-am", "950KJRAM": "kjr-am", "950KJR": "kjr-am", SPORTSRADIO950KJR: "kjr-am",
    SPORTSRADIO933KJRFM: "kjr-fm",
    WMVP: "wmvp-am", WMVPAM: "wmvp-am", WMVP1000: "wmvp-am", ESPNWMVPAM1000: "wmvp-am",
    ESPN1000: "wmvp-am", ESPNCHICAGOENGLISH: "wmvp-am", ESPNCHICAGO1000: "wmvp-am",
    WJFKFM: "wjfk-fm", WJFK1067FM: "wjfk-fm", WJFK1067THEFAN: "wjfk-fm", "1067THEFAN": "wjfk-fm",
    KOA: "koa-am", KOAAM: "koa-am", KOA850AM: "koa-am", KOA850AM941FM: "koa-am",
    WPEN: "wpen-fm", WPENFM: "wpen-fm", "975THEFANATIC": "wpen-fm",
    KGBAM: "kgb-am", SANDIEGOSPORTS760: "kgb-am", KJRFM: "kjr-fm", "933KJRFM": "kjr-fm",
    WODC: "wodc-fm", WODCFM: "wodc-fm", "933THEBUS": "wodc-fm",
    WEPN: "wepn-am", WEPNAM: "wepn-am", ESPNNEWYORK1050: "wepn-am",
    WHSQ880: "espn-new-york", WHSQ880AM: "espn-new-york", AUDACYMETSRADIOWHSQ880AM: "espn-new-york",
    "710KIROAM": "kiro-am", KFANFM1003: "kfan", KFAN1003FM: "kfan", "1003KFAN": "kfan",
    "929THEGAME": "wzgc-fm", "923THEFANWKRK": "wkrk-fm", "923THEFAN": "wkrk-fm",
    "971THEFAN": "wbns-fm", "971THETICKET": "wxyt-fm",
    WWJ: "wwj-am", WWJAM: "wwj-am", WWJ950AM: "wwj-am", WWJAM950: "wwj-am",
    WWJNEWSRADIO950: "wwj-am",
    KIRO710AM: "kiro-am", SEATTLESPORTS710AM: "kiro-am", SEATTLESPORTS710: "kiro-am",
    KLACAM570: "klac", DODGERSRADIOAM570: "klac", KWFN973: "kwfn-fm", "1053KRLD": "krld-fm",
    WXYT971FM: "wxyt-fm", SN590THEFAN: "sportsnet-590", ESPN880AM: "espn-new-york",
    WHSQ: "espn-new-york", KFXNFM: "kfan", CKGM: "tsn-690", CHUMAM: "tsn-1050",
    WEEI: "weei-fm", WEEIFM: "weei-fm", WEEI937: "weei-fm",
    WBZFM: "wbz-fm", "985THESPORTSHUB": "wbz-fm", "985FMTHESPORTSHUB": "wbz-fm", WBZAM: "wbz-am",
    WFAN: "wfan", WFANFM: "wfan", WFANAM: "wfan", WFAN6601019FM: "wfan",
    WXYTFM: "wxyt-fm", "971FMTHETICKET": "wxyt-fm",
    WSCR: "wscr", "1043THESCORE": "wscr", KIRO: "kiro-am", KIROAM: "kiro-am",
    SN590: "sportsnet-590", CJCL: "sportsnet-590", SPORTSNET590: "sportsnet-590",
    SPORTSNET590THEFAN: "sportsnet-590", TSN1050: "tsn-1050", TSNRADIO1050: "tsn-1050",
    TSN690: "tsn-690", TSNRADIO690: "tsn-690", KWFN: "kwfn-fm", KWFNFM: "kwfn-fm",
    WIP: "wip-fm", WIPFM: "wip-fm", "94WIP": "wip-fm", WZGC: "wzgc-fm", WZGCFM: "wzgc-fm",
    KRLDFM: "krld-fm", KRLD1053THEFAN: "krld-fm", "1053THEFAN": "krld-fm",
    KDKAFM: "kdka-fm", SPORTSRADIO937KDKATHEFAN: "kdka-fm",
    WBNSFM: "wbns-fm", WKRKFM: "wkrk-fm", KKFNFM: "kkfn-fm", KLAC: "klac", AM570LASPORTS: "klac",
    KFANPLUSFM967: "kfan-plus", KFANPLUS967FM: "kfan-plus", KFANPLUS: "kfan-plus",
    KFAN: "kfan", KFAN1003: "kfan", "880ESPNNEWYORK": "espn-new-york", ESPNNEWYORK880: "espn-new-york",
    BBCRADIO5LIVE: "bbc-radio-5-live", BBC5LIVE: "bbc-radio-5-live",
    TALKSPORT: "talksport", TALKSPORT2: "talksport-2", OFFTHEBALL: "off-the-ball"
};

function usualStation(team) {
    return teams[team] || "";
}

function listedStations(labels, available) {
    const matches = [];
    function match(label) {
        const station = aliases[label.toUpperCase().replace(/[^A-Z0-9+]/g, "")];
        if (station && (available === null || available.includes(station)) && !matches.includes(station))
            matches.push(station);
        return !!station;
    }
    for (const label of labels || []) {
        // Try the whole spelling first (e.g. KBME's AM/HD simulcast).
        // Published lists use spaced slashes, commas or "and". Match complete
        // entries only, never a substring of an unknown station name.
        if (typeof label !== "string" || match(label))
            continue;
        const parts = label.split(/\s+(?:\/|and)\s+|,\s+/i);
        if (parts.length < 2 || parts.length > 8)
            continue;
        for (let i = 0; i < parts.length; ++i) {
            // "WEEI / 850 AM" does not identify the Boston FM feed.
            if (/^[A-Z]{3,4}$/i.test(parts[i]) && /^\d+(?:\.\d+)?\s*(?:AM|FM)$/i.test(parts[i + 1] || ""))
                continue;
            match(parts[i]);
        }
    }
    return matches;
}

function listed(labels, available) {
    return listedStations(labels, available)[0] || "";
}

// Published UK radio rights cover the 2025/26 through 2028/29 seasons.
// Only infer a network in unambiguous standalone slots. Never guess which
// simultaneous match is on the primary station or assign a Saturday 3pm game.
function ukStation(game, slate) {
    const time = game.start;
    if (!time || time < Date.UTC(2025, 7) || time >= Date.UTC(2029, 5)
            || slate.some(g => g.id !== game.id && g.league === "ENG.1" && Math.abs(g.start - time) < 105 * 60000))
        return "";
    const year = new Date(time).getUTCFullYear();
    function change(month) {
        const last = new Date(Date.UTC(year, month, 31, 1));
        return last.getTime() - last.getUTCDay() * 86400000;
    }
    const kickoff = new Date(time + (time >= change(2) && time < change(9) ? 3600000 : 0));
    const day = kickoff.getUTCDay(), minute = kickoff.getUTCHours() * 60 + kickoff.getUTCMinutes();
    if ((day === 6 && minute === 750) || ([1, 5].includes(day) && minute >= 1170 && minute <= 1200))
        return "talksport";
    if ((day === 6 && minute === 1050) || (day === 0 && [840, 990].includes(minute)))
        return "bbc-radio-5-live";
    return "";
}

function overlaps(game, other) {
    return other.id !== game.id && !other.finished && !["canceled", "postponed"].includes(other.status)
        && (other.live && game.live || !!(other.start && game.start && Math.abs(other.start - game.start) < 2 * 3600000));
}

// A competing team may have moved to an alternate. Request only the visible
// matchup and simultaneous games sharing one of its usual stations.
function relevantClubs(game, slate) {
    if (!game)
        return [];
    const stations = [teams[game.a], teams[game.b]].filter(Boolean);
    return slate.filter(g => ["NHL", "NFL"].includes(g.league) && (g.id === game.id ||
        (overlaps(game, g) && (stations.includes(teams[g.a]) || stations.includes(teams[g.b])))));
}

// Match each published side independently. A club listing already joined to
// the slate must still agree on game ID, both teams and the exact start.
function assignments(game, schedule, currentClubs = []) {
    const baseball = game.league === "MLB";
    const exact = game.start ? schedule.filter(g => g.a === game.a && g.b === game.b && g.start === game.start
        && (baseball || (["NHL", "NFL"].includes(game.league) && g.id === game.id))) : [];
    const bundled = game.league === "NHL" ? Nhl.lookup(game)
                  : game.league === "NBA" ? Raptors.lookup(game)
                  : game.league === "MENS-COLLEGE-BASKETBALL" ? College.lookup(game) : {};
    const result = {};
    for (const key of ["home", "away", "national"]) {
        const rows = baseball ? exact : exact.filter(g => g.radio?.[key]?.length);
        const labels = rows.length === 1 ? rows[0].radio?.[key] : null;
        if (labels?.length)
            result[key] = {labels, reason: baseball ? "MLB listing" : "Club schedule"};
        else if (game.radio?.[key]?.length)
            result[key] = {labels: game.radio[key], reason: "Game listing"};
        // A fresh page can withdraw an assignment from the offline snapshot.
        else if (bundled[key]?.length && !currentClubs.includes(key === "home" ? game.b : game.a))
            result[key] = {labels: bundled[key], reason: "Team listing"};
    }
    return result;
}

function stationLabels(game, key, listing) {
    const team = key === "home" ? game.b : key === "away" ? game.a : "";
    // Baltimore and Tampa both have 98 Rock at 97.9 FM. Require team context.
    if (team === "nfl:33" || team === "mlb:1")
        return listing.labels.map(label => /^98 Rock (?:97\.9 FM|\(97\.9 FM\))$/i.test(label) ? "WIYY-FM" : label);
    if (team === "nfl:2")
        return listing.labels.map(label => /^97 Rock$/i.test(label) ? "WGRF-FM" : label);
    if (team === "nhl:54")
        return listing.labels.map(label => /^105\.7 Máxima$/i.test(label) ? "KOAS-FM" : label);
    if (team === "nfl:27" && listing.reason === "Club schedule")
        return listing.labels.map(label => label === "98ROCK" ? "WXTB-FM" : label);
    // A frequency alone cannot distinguish New York and Toronto.
    return team === "nhl:3" ? listing.labels.map(label => label === "ESPN 1050 AM" ? "WEPN-AM" : label)
                            : listing.labels;
}

// A slate can contain hundreds of games. Index competing station claims once
// for that exact schedule snapshot, only if a station needs a conflict check.
// Keep time, live status, preferences and station health out of the buckets.
function competition(slate, schedule, available, currentClubs = []) {
    const named = new Map(), usual = new Map()
    let ready = false
    function claim(bucket, station, game) {
        if (!bucket.has(station))
            bucket.set(station, [])
        bucket.get(station).push(game)
    }
    function build() {
        for (const other of slate) {
            if (other.finished || other.status === "canceled" || other.status === "postponed")
                continue
            const listings = assignments(other, schedule, currentClubs)
            for (const key of ["home", "away", "national"]) {
                const listing = listings[key]
                const ids = listing ? listedStations(stationLabels(other, key, listing), null) : []
                for (const station of ids)
                    claim(named, station, other)
                if (key === "national")
                    continue
                const fallback = teams[key === "home" ? other.b : other.a]
                // A published alternate frees the usual station. Unrecognized
                // spellings are ambiguous except on reviewed NHL club pages.
                if (fallback && (!listing || (listing.reason !== "Team listing"
                        && !ids.some(id => available.includes(id))
                        && !(other.league === "NHL" && listing.reason === "Club schedule"))))
                    claim(usual, fallback, other)
            }
        }
        ready = true
    }
    return (game, station, includeUsual) => {
        if (!ready)
            build()
        const overlapsGame = other => overlaps(game, other)
        return !!named.get(station)?.some(overlapsGame)
            || (includeUsual && !!usual.get(station)?.some(overlapsGame))
    }
}

function resolve(game, slate, schedule, available, favorites, prefs, override, currentClubs = [], failed = () => false,
                 competing = null) {
    const feeds = [], missing = [], conflicts = [], shared = [];
    const result = {feeds, missing, conflicts, shared};
    if (!game)
        return result;
    const listings = assignments(game, schedule, currentClubs);
    const clash = competing || competition(slate, schedule, available, currentClubs)
    const sides = [{team: game.b, key: "home"}, {team: game.a, key: "away"}];
    if (favorites.find(id => id === game.a || id === game.b) === game.a)
        sides.reverse();
    function add(station, side, reason) {
        if (!station || !available.includes(station) || feeds.some(row => row.station === station))
            return;
        if (reason !== "Team radio" && clash(game, station, false))
            shared.push(station);
        feeds.push({station, side, reason});
    }
    for (const [key, listing] of Object.entries(listings)) {
        listing.stations = listedStations(stationLabels(game, key, listing), available);
        if (!listing.stations.length)
            missing.push({side: key, label: listing.labels[0]});
    }
    add(override, "", "Saved for this game");
    if (feeds.length) {
        const covered = (listings.home && listings.away)
            || sides.some(side => listings[side.key] && teams[side.team] === override);
        if (covered && !Object.values(listings).some(row => row.stations.includes(override)))
            conflicts.push(override);
        // A saved station should never hide a listed alternative when
        // another game claims it or this game's assignment has changed.
        if (!failed(override) && !conflicts.length && !shared.length)
            return result;
    }
    for (const side of sides) {
        const saved = prefs[side.team];
        add(saved, side.key, "Saved for team");
        if (saved && saved !== override && available.includes(saved) && listings[side.key] && !listings[side.key].stations.includes(saved))
            conflicts.push(saved);
    }
    for (const key of [sides[0].key, sides[1].key, "national"]) {
        const listing = listings[key];
        if (listing) {
            for (const station of listing.stations)
                add(station, key, listing.reason);
        }
    }
    for (const side of sides) {
        if (listings[side.key] || feeds.some(row => row.side === side.key
                && !failed(row.station) && !shared.includes(row.station)))
            continue;
        const station = teams[side.team];
        if (!station)
            continue;
        if (clash(game, station, true))
            result.overlap = true;
        else
            add(station, side.key, "Team radio");
    }
    if (game.league === "ENG.1" && !Object.keys(listings).length && feeds.every(row => failed(row.station)))
        add(ukStation(game, slate), "", "UK radio slot");
    // Keep both options visible, with a clear feed ahead of a shared one.
    // Stable ordering preserves favorites and published alternates per side.
    if (shared.length)
        result.feeds = feeds.filter(row => !shared.includes(row.station))
            .concat(feeds.filter(row => shared.includes(row.station)));
    return result;
}

function choices(game, slate, schedule, available, favorites, prefs, override) {
    return resolve(game, slate, schedule, available, favorites, prefs, override).feeds;
}

// Station-published limits, not a location check or a promise of carriage.
function restriction(game, station) {
    if (!game)
        return "";
    return teamRestriction(game.a, station) || teamRestriction(game.b, station);
}

function teamRestriction(team, station) {
    if (station === "koa-am" && team === "nfl:7")
        return "Broncos streams on iHeartRadio are limited to 100 miles from Empower Field at Mile High.";
    if (station === "weei-fm" && team === "mlb:2")
        return "Red Sox streams are limited to New England except Fairfield County, CT.";
    if (station === "wfan" && team === "mlb:10")
        return "Yankees streams are regional. Coverage varies by state and county.";
    if (station === "wscr" && team === "mlb:16")
        return "Cubs streams are limited to parts of Illinois, Indiana and Iowa.";
    return "";
}
