// 转写自 modules/book/src/main/java/me/ag2s/epublib/domain/Relator.java
// 闭包 1 文件 / effectiveIncludeLoc=1143 / coupledLoc=0 / manualExtractions=0 / unresolved=0（完全自闭合）。
// 上游是 Java enum：220 个常量 + (code, name) 两字段 + getCode/getName + static byCode。
// 逐项对应：enum 常量表（顺序即 values() 顺序）、ordinal、name()、toString()、getCode()、getName()、byCode()。
// 注意：AUTHOR_IN_QUOTATIONS_OR_TEXT_EXTRACTS 与 AUTHOR_OF_AFTERWORD_COLOPHON_ETC 在源码里跨两行声明，
// 表按声明顺序解析，行号断行不影响 ordinal。
//
// 未转写（见 README「转写面」）：enum 隐式 API valueOf(String) 未实现；
// equals/hashCode/clone/readResolve 属 Object/Enum 隐式语义，不在 golden 证据面。

export class Relator {
  private readonly enumName: string;
  private readonly ordinalValue: number;
  private readonly codeValue: string;
  private readonly nameValue: string;

  public constructor(enumName: string, ordinal: number, code: string, name: string) {
    this.enumName = enumName;
    this.ordinalValue = ordinal;
    this.codeValue = code;
    this.nameValue = name;
  }

  /** Java Enum.name()：常量标识符（大写），与 getName() 的展示名不是一回事。 */
  public name(): string {
    return this.enumName;
  }

  /** Java Enum.ordinal()：声明顺序下标（0 起）。 */
  public ordinal(): number {
    return this.ordinalValue;
  }

  public getCode(): string {
    return this.codeValue;
  }

  public getName(): string {
    return this.nameValue;
  }

  /** Java Enum.toString() 直接返回 name()。 */
  public toString(): string {
    return this.enumName;
  }
}

/** Java String.equalsIgnoreCase 的等价实现：等长 + 逐码元相等/大写相等/小写相等。 */
export function javaEqualsIgnoreCase(a: string, b: string | null): boolean {
  if (b === null) {
    return false;
  }
  if (a === b) {
    return true;
  }
  if (a.length !== b.length) {
    return false;
  }
  for (let i: number = 0; i < a.length; i++) {
    const c1: string = a.charAt(i);
    const c2: string = b.charAt(i);
    if (c1 === c2) {
      continue;
    }
    if (c1.toUpperCase() === c2.toUpperCase()) {
      continue;
    }
    if (c1.toLowerCase() === c2.toLowerCase()) {
      continue;
    }
    return false;
  }
  return true;
}

/** Java Relator.values()：声明顺序（= 上游源码顺序，不是字典序）。 */
export const RELATORS: Relator[] = [
  new Relator("ACTOR", 0, "act", "Actor"),
  new Relator("ADAPTER", 1, "adp", "Adapter"),
  new Relator("ANALYST", 2, "anl", "Analyst"),
  new Relator("ANIMATOR", 3, "anm", "Animator"),
  new Relator("ANNOTATOR", 4, "ann", "Annotator"),
  new Relator("APPLICANT", 5, "app", "Applicant"),
  new Relator("ARCHITECT", 6, "arc", "Architect"),
  new Relator("ARRANGER", 7, "arr", "Arranger"),
  new Relator("ART_COPYIST", 8, "acp", "Art copyist"),
  new Relator("ARTIST", 9, "art", "Artist"),
  new Relator("ARTISTIC_DIRECTOR", 10, "ard", "Artistic director"),
  new Relator("ASSIGNEE", 11, "asg", "Assignee"),
  new Relator("ASSOCIATED_NAME", 12, "asn", "Associated name"),
  new Relator("ATTRIBUTED_NAME", 13, "att", "Attributed name"),
  new Relator("AUCTIONEER", 14, "auc", "Auctioneer"),
  new Relator("AUTHOR", 15, "aut", "Author"),
  new Relator("AUTHOR_IN_QUOTATIONS_OR_TEXT_EXTRACTS", 16, "aqt", "Author in quotations or text extracts"),
  new Relator("AUTHOR_OF_AFTERWORD_COLOPHON_ETC", 17, "aft", "Author of afterword, colophon, etc."),
  new Relator("AUTHOR_OF_DIALOG", 18, "aud", "Author of dialog"),
  new Relator("AUTHOR_OF_INTRODUCTION_ETC", 19, "aui", "Author of introduction, etc."),
  new Relator("AUTHOR_OF_SCREENPLAY_ETC", 20, "aus", "Author of screenplay, etc."),
  new Relator("BIBLIOGRAPHIC_ANTECEDENT", 21, "ant", "Bibliographic antecedent"),
  new Relator("BINDER", 22, "bnd", "Binder"),
  new Relator("BINDING_DESIGNER", 23, "bdd", "Binding designer"),
  new Relator("BLURB_WRITER", 24, "blw", "Blurb writer"),
  new Relator("BOOK_DESIGNER", 25, "bkd", "Book designer"),
  new Relator("BOOK_PRODUCER", 26, "bkp", "Book producer"),
  new Relator("BOOKJACKET_DESIGNER", 27, "bjd", "Bookjacket designer"),
  new Relator("BOOKPLATE_DESIGNER", 28, "bpd", "Bookplate designer"),
  new Relator("BOOKSELLER", 29, "bsl", "Bookseller"),
  new Relator("CALLIGRAPHER", 30, "cll", "Calligrapher"),
  new Relator("CARTOGRAPHER", 31, "ctg", "Cartographer"),
  new Relator("CENSOR", 32, "cns", "Censor"),
  new Relator("CHOREOGRAPHER", 33, "chr", "Choreographer"),
  new Relator("CINEMATOGRAPHER", 34, "cng", "Cinematographer"),
  new Relator("CLIENT", 35, "cli", "Client"),
  new Relator("COLLABORATOR", 36, "clb", "Collaborator"),
  new Relator("COLLECTOR", 37, "col", "Collector"),
  new Relator("COLLOTYPER", 38, "clt", "Collotyper"),
  new Relator("COLORIST", 39, "clr", "Colorist"),
  new Relator("COMMENTATOR", 40, "cmm", "Commentator"),
  new Relator("COMMENTATOR_FOR_WRITTEN_TEXT", 41, "cwt", "Commentator for written text"),
  new Relator("COMPILER", 42, "com", "Compiler"),
  new Relator("COMPLAINANT", 43, "cpl", "Complainant"),
  new Relator("COMPLAINANT_APPELLANT", 44, "cpt", "Complainant-appellant"),
  new Relator("COMPLAINANT_APPELLEE", 45, "cpe", "Complainant-appellee"),
  new Relator("COMPOSER", 46, "cmp", "Composer"),
  new Relator("COMPOSITOR", 47, "cmt", "Compositor"),
  new Relator("CONCEPTOR", 48, "ccp", "Conceptor"),
  new Relator("CONDUCTOR", 49, "cnd", "Conductor"),
  new Relator("CONSERVATOR", 50, "con", "Conservator"),
  new Relator("CONSULTANT", 51, "csl", "Consultant"),
  new Relator("CONSULTANT_TO_A_PROJECT", 52, "csp", "Consultant to a project"),
  new Relator("CONTESTANT", 53, "cos", "Contestant"),
  new Relator("CONTESTANT_APPELLANT", 54, "cot", "Contestant-appellant"),
  new Relator("CONTESTANT_APPELLEE", 55, "coe", "Contestant-appellee"),
  new Relator("CONTESTEE", 56, "cts", "Contestee"),
  new Relator("CONTESTEE_APPELLANT", 57, "ctt", "Contestee-appellant"),
  new Relator("CONTESTEE_APPELLEE", 58, "cte", "Contestee-appellee"),
  new Relator("CONTRACTOR", 59, "ctr", "Contractor"),
  new Relator("CONTRIBUTOR", 60, "ctb", "Contributor"),
  new Relator("COPYRIGHT_CLAIMANT", 61, "cpc", "Copyright claimant"),
  new Relator("COPYRIGHT_HOLDER", 62, "cph", "Copyright holder"),
  new Relator("CORRECTOR", 63, "crr", "Corrector"),
  new Relator("CORRESPONDENT", 64, "crp", "Correspondent"),
  new Relator("COSTUME_DESIGNER", 65, "cst", "Costume designer"),
  new Relator("COVER_DESIGNER", 66, "cov", "Cover designer"),
  new Relator("CREATOR", 67, "cre", "Creator"),
  new Relator("CURATOR_OF_AN_EXHIBITION", 68, "cur", "Curator of an exhibition"),
  new Relator("DANCER", 69, "dnc", "Dancer"),
  new Relator("DATA_CONTRIBUTOR", 70, "dtc", "Data contributor"),
  new Relator("DATA_MANAGER", 71, "dtm", "Data manager"),
  new Relator("DEDICATEE", 72, "dte", "Dedicatee"),
  new Relator("DEDICATOR", 73, "dto", "Dedicator"),
  new Relator("DEFENDANT", 74, "dfd", "Defendant"),
  new Relator("DEFENDANT_APPELLANT", 75, "dft", "Defendant-appellant"),
  new Relator("DEFENDANT_APPELLEE", 76, "dfe", "Defendant-appellee"),
  new Relator("DEGREE_GRANTOR", 77, "dgg", "Degree grantor"),
  new Relator("DELINEATOR", 78, "dln", "Delineator"),
  new Relator("DEPICTED", 79, "dpc", "Depicted"),
  new Relator("DEPOSITOR", 80, "dpt", "Depositor"),
  new Relator("DESIGNER", 81, "dsr", "Designer"),
  new Relator("DIRECTOR", 82, "drt", "Director"),
  new Relator("DISSERTANT", 83, "dis", "Dissertant"),
  new Relator("DISTRIBUTION_PLACE", 84, "dbp", "Distribution place"),
  new Relator("DISTRIBUTOR", 85, "dst", "Distributor"),
  new Relator("DONOR", 86, "dnr", "Donor"),
  new Relator("DRAFTSMAN", 87, "drm", "Draftsman"),
  new Relator("DUBIOUS_AUTHOR", 88, "dub", "Dubious author"),
  new Relator("EDITOR", 89, "edt", "Editor"),
  new Relator("ELECTRICIAN", 90, "elg", "Electrician"),
  new Relator("ELECTROTYPER", 91, "elt", "Electrotyper"),
  new Relator("ENGINEER", 92, "eng", "Engineer"),
  new Relator("ENGRAVER", 93, "egr", "Engraver"),
  new Relator("ETCHER", 94, "etr", "Etcher"),
  new Relator("EVENT_PLACE", 95, "evp", "Event place"),
  new Relator("EXPERT", 96, "exp", "Expert"),
  new Relator("FACSIMILIST", 97, "fac", "Facsimilist"),
  new Relator("FIELD_DIRECTOR", 98, "fld", "Field director"),
  new Relator("FILM_EDITOR", 99, "flm", "Film editor"),
  new Relator("FIRST_PARTY", 100, "fpy", "First party"),
  new Relator("FORGER", 101, "frg", "Forger"),
  new Relator("FORMER_OWNER", 102, "fmo", "Former owner"),
  new Relator("FUNDER", 103, "fnd", "Funder"),
  new Relator("GEOGRAPHIC_INFORMATION_SPECIALIST", 104, "gis", "Geographic information specialist"),
  new Relator("HONOREE", 105, "hnr", "Honoree"),
  new Relator("HOST", 106, "hst", "Host"),
  new Relator("ILLUMINATOR", 107, "ilu", "Illuminator"),
  new Relator("ILLUSTRATOR", 108, "ill", "Illustrator"),
  new Relator("INSCRIBER", 109, "ins", "Inscriber"),
  new Relator("INSTRUMENTALIST", 110, "itr", "Instrumentalist"),
  new Relator("INTERVIEWEE", 111, "ive", "Interviewee"),
  new Relator("INTERVIEWER", 112, "ivr", "Interviewer"),
  new Relator("INVENTOR", 113, "inv", "Inventor"),
  new Relator("LABORATORY", 114, "lbr", "Laboratory"),
  new Relator("LABORATORY_DIRECTOR", 115, "ldr", "Laboratory director"),
  new Relator("LANDSCAPE_ARCHITECT", 116, "lsa", "Landscape architect"),
  new Relator("LEAD", 117, "led", "Lead"),
  new Relator("LENDER", 118, "len", "Lender"),
  new Relator("LIBELANT", 119, "lil", "Libelant"),
  new Relator("LIBELANT_APPELLANT", 120, "lit", "Libelant-appellant"),
  new Relator("LIBELANT_APPELLEE", 121, "lie", "Libelant-appellee"),
  new Relator("LIBELEE", 122, "lel", "Libelee"),
  new Relator("LIBELEE_APPELLANT", 123, "let", "Libelee-appellant"),
  new Relator("LIBELEE_APPELLEE", 124, "lee", "Libelee-appellee"),
  new Relator("LIBRETTIST", 125, "lbt", "Librettist"),
  new Relator("LICENSEE", 126, "lse", "Licensee"),
  new Relator("LICENSOR", 127, "lso", "Licensor"),
  new Relator("LIGHTING_DESIGNER", 128, "lgd", "Lighting designer"),
  new Relator("LITHOGRAPHER", 129, "ltg", "Lithographer"),
  new Relator("LYRICIST", 130, "lyr", "Lyricist"),
  new Relator("MANUFACTURER", 131, "mfr", "Manufacturer"),
  new Relator("MARBLER", 132, "mrb", "Marbler"),
  new Relator("MARKUP_EDITOR", 133, "mrk", "Markup editor"),
  new Relator("METADATA_CONTACT", 134, "mdc", "Metadata contact"),
  new Relator("METAL_ENGRAVER", 135, "mte", "Metal-engraver"),
  new Relator("MODERATOR", 136, "mod", "Moderator"),
  new Relator("MONITOR", 137, "mon", "Monitor"),
  new Relator("MUSIC_COPYIST", 138, "mcp", "Music copyist"),
  new Relator("MUSICAL_DIRECTOR", 139, "msd", "Musical director"),
  new Relator("MUSICIAN", 140, "mus", "Musician"),
  new Relator("NARRATOR", 141, "nrt", "Narrator"),
  new Relator("OPPONENT", 142, "opn", "Opponent"),
  new Relator("ORGANIZER_OF_MEETING", 143, "orm", "Organizer of meeting"),
  new Relator("ORIGINATOR", 144, "org", "Originator"),
  new Relator("OTHER", 145, "oth", "Other"),
  new Relator("OWNER", 146, "own", "Owner"),
  new Relator("PAPERMAKER", 147, "ppm", "Papermaker"),
  new Relator("PATENT_APPLICANT", 148, "pta", "Patent applicant"),
  new Relator("PATENT_HOLDER", 149, "pth", "Patent holder"),
  new Relator("PATRON", 150, "pat", "Patron"),
  new Relator("PERFORMER", 151, "prf", "Performer"),
  new Relator("PERMITTING_AGENCY", 152, "pma", "Permitting agency"),
  new Relator("PHOTOGRAPHER", 153, "pht", "Photographer"),
  new Relator("PLAINTIFF", 154, "ptf", "Plaintiff"),
  new Relator("PLAINTIFF_APPELLANT", 155, "ptt", "Plaintiff-appellant"),
  new Relator("PLAINTIFF_APPELLEE", 156, "pte", "Plaintiff-appellee"),
  new Relator("PLATEMAKER", 157, "plt", "Platemaker"),
  new Relator("PRINTER", 158, "prt", "Printer"),
  new Relator("PRINTER_OF_PLATES", 159, "pop", "Printer of plates"),
  new Relator("PRINTMAKER", 160, "prm", "Printmaker"),
  new Relator("PROCESS_CONTACT", 161, "prc", "Process contact"),
  new Relator("PRODUCER", 162, "pro", "Producer"),
  new Relator("PRODUCTION_MANAGER", 163, "pmn", "Production manager"),
  new Relator("PRODUCTION_PERSONNEL", 164, "prd", "Production personnel"),
  new Relator("PROGRAMMER", 165, "prg", "Programmer"),
  new Relator("PROJECT_DIRECTOR", 166, "pdr", "Project director"),
  new Relator("PROOFREADER", 167, "pfr", "Proofreader"),
  new Relator("PUBLICATION_PLACE", 168, "pup", "Publication place"),
  new Relator("PUBLISHER", 169, "pbl", "Publisher"),
  new Relator("PUBLISHING_DIRECTOR", 170, "pbd", "Publishing director"),
  new Relator("PUPPETEER", 171, "ppt", "Puppeteer"),
  new Relator("RECIPIENT", 172, "rcp", "Recipient"),
  new Relator("RECORDING_ENGINEER", 173, "rce", "Recording engineer"),
  new Relator("REDACTOR", 174, "red", "Redactor"),
  new Relator("RENDERER", 175, "ren", "Renderer"),
  new Relator("REPORTER", 176, "rpt", "Reporter"),
  new Relator("REPOSITORY", 177, "rps", "Repository"),
  new Relator("RESEARCH_TEAM_HEAD", 178, "rth", "Research team head"),
  new Relator("RESEARCH_TEAM_MEMBER", 179, "rtm", "Research team member"),
  new Relator("RESEARCHER", 180, "res", "Researcher"),
  new Relator("RESPONDENT", 181, "rsp", "Respondent"),
  new Relator("RESPONDENT_APPELLANT", 182, "rst", "Respondent-appellant"),
  new Relator("RESPONDENT_APPELLEE", 183, "rse", "Respondent-appellee"),
  new Relator("RESPONSIBLE_PARTY", 184, "rpy", "Responsible party"),
  new Relator("RESTAGER", 185, "rsg", "Restager"),
  new Relator("REVIEWER", 186, "rev", "Reviewer"),
  new Relator("RUBRICATOR", 187, "rbr", "Rubricator"),
  new Relator("SCENARIST", 188, "sce", "Scenarist"),
  new Relator("SCIENTIFIC_ADVISOR", 189, "sad", "Scientific advisor"),
  new Relator("SCRIBE", 190, "scr", "Scribe"),
  new Relator("SCULPTOR", 191, "scl", "Sculptor"),
  new Relator("SECOND_PARTY", 192, "spy", "Second party"),
  new Relator("SECRETARY", 193, "sec", "Secretary"),
  new Relator("SET_DESIGNER", 194, "std", "Set designer"),
  new Relator("SIGNER", 195, "sgn", "Signer"),
  new Relator("SINGER", 196, "sng", "Singer"),
  new Relator("SOUND_DESIGNER", 197, "sds", "Sound designer"),
  new Relator("SPEAKER", 198, "spk", "Speaker"),
  new Relator("SPONSOR", 199, "spn", "Sponsor"),
  new Relator("STAGE_MANAGER", 200, "stm", "Stage manager"),
  new Relator("STANDARDS_BODY", 201, "stn", "Standards body"),
  new Relator("STEREOTYPER", 202, "str", "Stereotyper"),
  new Relator("STORYTELLER", 203, "stl", "Storyteller"),
  new Relator("SUPPORTING_HOST", 204, "sht", "Supporting host"),
  new Relator("SURVEYOR", 205, "srv", "Surveyor"),
  new Relator("TEACHER", 206, "tch", "Teacher"),
  new Relator("TECHNICAL_DIRECTOR", 207, "tcd", "Technical director"),
  new Relator("THESIS_ADVISOR", 208, "ths", "Thesis advisor"),
  new Relator("TRANSCRIBER", 209, "trc", "Transcriber"),
  new Relator("TRANSLATOR", 210, "trl", "Translator"),
  new Relator("TYPE_DESIGNER", 211, "tyd", "Type designer"),
  new Relator("TYPOGRAPHER", 212, "tyg", "Typographer"),
  new Relator("UNIVERSITY_PLACE", 213, "uvp", "University place"),
  new Relator("VIDEOGRAPHER", 214, "vdg", "Videographer"),
  new Relator("VOCALIST", 215, "voc", "Vocalist"),
  new Relator("WITNESS", 216, "wit", "Witness"),
  new Relator("WOOD_ENGRAVER", 217, "wde", "Wood-engraver"),
  new Relator("WOODCUTTER", 218, "wdc", "Woodcutter"),
  new Relator("WRITER_OF_ACCOMPANYING_MATERIAL", 219, "wam", "Writer of accompanying material"),
];

/** Java Relator.byCode(String)：遍历 values() 逐项 equalsIgnoreCase，首个命中即返回，未命中返回 null。 */
export function byCode(code: string | null): Relator | null {
  for (let i: number = 0; i < RELATORS.length; i++) {
    const relator: Relator = RELATORS[i];
    if (javaEqualsIgnoreCase(relator.getCode(), code)) {
      return relator;
    }
  }
  return null;
}

export const ACTOR: Relator = RELATORS[0];
export const ADAPTER: Relator = RELATORS[1];
export const ANALYST: Relator = RELATORS[2];
export const ANIMATOR: Relator = RELATORS[3];
export const ANNOTATOR: Relator = RELATORS[4];
export const APPLICANT: Relator = RELATORS[5];
export const ARCHITECT: Relator = RELATORS[6];
export const ARRANGER: Relator = RELATORS[7];
export const ART_COPYIST: Relator = RELATORS[8];
export const ARTIST: Relator = RELATORS[9];
export const ARTISTIC_DIRECTOR: Relator = RELATORS[10];
export const ASSIGNEE: Relator = RELATORS[11];
export const ASSOCIATED_NAME: Relator = RELATORS[12];
export const ATTRIBUTED_NAME: Relator = RELATORS[13];
export const AUCTIONEER: Relator = RELATORS[14];
export const AUTHOR: Relator = RELATORS[15];
export const AUTHOR_IN_QUOTATIONS_OR_TEXT_EXTRACTS: Relator = RELATORS[16];
export const AUTHOR_OF_AFTERWORD_COLOPHON_ETC: Relator = RELATORS[17];
export const AUTHOR_OF_DIALOG: Relator = RELATORS[18];
export const AUTHOR_OF_INTRODUCTION_ETC: Relator = RELATORS[19];
export const AUTHOR_OF_SCREENPLAY_ETC: Relator = RELATORS[20];
export const BIBLIOGRAPHIC_ANTECEDENT: Relator = RELATORS[21];
export const BINDER: Relator = RELATORS[22];
export const BINDING_DESIGNER: Relator = RELATORS[23];
export const BLURB_WRITER: Relator = RELATORS[24];
export const BOOK_DESIGNER: Relator = RELATORS[25];
export const BOOK_PRODUCER: Relator = RELATORS[26];
export const BOOKJACKET_DESIGNER: Relator = RELATORS[27];
export const BOOKPLATE_DESIGNER: Relator = RELATORS[28];
export const BOOKSELLER: Relator = RELATORS[29];
export const CALLIGRAPHER: Relator = RELATORS[30];
export const CARTOGRAPHER: Relator = RELATORS[31];
export const CENSOR: Relator = RELATORS[32];
export const CHOREOGRAPHER: Relator = RELATORS[33];
export const CINEMATOGRAPHER: Relator = RELATORS[34];
export const CLIENT: Relator = RELATORS[35];
export const COLLABORATOR: Relator = RELATORS[36];
export const COLLECTOR: Relator = RELATORS[37];
export const COLLOTYPER: Relator = RELATORS[38];
export const COLORIST: Relator = RELATORS[39];
export const COMMENTATOR: Relator = RELATORS[40];
export const COMMENTATOR_FOR_WRITTEN_TEXT: Relator = RELATORS[41];
export const COMPILER: Relator = RELATORS[42];
export const COMPLAINANT: Relator = RELATORS[43];
export const COMPLAINANT_APPELLANT: Relator = RELATORS[44];
export const COMPLAINANT_APPELLEE: Relator = RELATORS[45];
export const COMPOSER: Relator = RELATORS[46];
export const COMPOSITOR: Relator = RELATORS[47];
export const CONCEPTOR: Relator = RELATORS[48];
export const CONDUCTOR: Relator = RELATORS[49];
export const CONSERVATOR: Relator = RELATORS[50];
export const CONSULTANT: Relator = RELATORS[51];
export const CONSULTANT_TO_A_PROJECT: Relator = RELATORS[52];
export const CONTESTANT: Relator = RELATORS[53];
export const CONTESTANT_APPELLANT: Relator = RELATORS[54];
export const CONTESTANT_APPELLEE: Relator = RELATORS[55];
export const CONTESTEE: Relator = RELATORS[56];
export const CONTESTEE_APPELLANT: Relator = RELATORS[57];
export const CONTESTEE_APPELLEE: Relator = RELATORS[58];
export const CONTRACTOR: Relator = RELATORS[59];
export const CONTRIBUTOR: Relator = RELATORS[60];
export const COPYRIGHT_CLAIMANT: Relator = RELATORS[61];
export const COPYRIGHT_HOLDER: Relator = RELATORS[62];
export const CORRECTOR: Relator = RELATORS[63];
export const CORRESPONDENT: Relator = RELATORS[64];
export const COSTUME_DESIGNER: Relator = RELATORS[65];
export const COVER_DESIGNER: Relator = RELATORS[66];
export const CREATOR: Relator = RELATORS[67];
export const CURATOR_OF_AN_EXHIBITION: Relator = RELATORS[68];
export const DANCER: Relator = RELATORS[69];
export const DATA_CONTRIBUTOR: Relator = RELATORS[70];
export const DATA_MANAGER: Relator = RELATORS[71];
export const DEDICATEE: Relator = RELATORS[72];
export const DEDICATOR: Relator = RELATORS[73];
export const DEFENDANT: Relator = RELATORS[74];
export const DEFENDANT_APPELLANT: Relator = RELATORS[75];
export const DEFENDANT_APPELLEE: Relator = RELATORS[76];
export const DEGREE_GRANTOR: Relator = RELATORS[77];
export const DELINEATOR: Relator = RELATORS[78];
export const DEPICTED: Relator = RELATORS[79];
export const DEPOSITOR: Relator = RELATORS[80];
export const DESIGNER: Relator = RELATORS[81];
export const DIRECTOR: Relator = RELATORS[82];
export const DISSERTANT: Relator = RELATORS[83];
export const DISTRIBUTION_PLACE: Relator = RELATORS[84];
export const DISTRIBUTOR: Relator = RELATORS[85];
export const DONOR: Relator = RELATORS[86];
export const DRAFTSMAN: Relator = RELATORS[87];
export const DUBIOUS_AUTHOR: Relator = RELATORS[88];
export const EDITOR: Relator = RELATORS[89];
export const ELECTRICIAN: Relator = RELATORS[90];
export const ELECTROTYPER: Relator = RELATORS[91];
export const ENGINEER: Relator = RELATORS[92];
export const ENGRAVER: Relator = RELATORS[93];
export const ETCHER: Relator = RELATORS[94];
export const EVENT_PLACE: Relator = RELATORS[95];
export const EXPERT: Relator = RELATORS[96];
export const FACSIMILIST: Relator = RELATORS[97];
export const FIELD_DIRECTOR: Relator = RELATORS[98];
export const FILM_EDITOR: Relator = RELATORS[99];
export const FIRST_PARTY: Relator = RELATORS[100];
export const FORGER: Relator = RELATORS[101];
export const FORMER_OWNER: Relator = RELATORS[102];
export const FUNDER: Relator = RELATORS[103];
export const GEOGRAPHIC_INFORMATION_SPECIALIST: Relator = RELATORS[104];
export const HONOREE: Relator = RELATORS[105];
export const HOST: Relator = RELATORS[106];
export const ILLUMINATOR: Relator = RELATORS[107];
export const ILLUSTRATOR: Relator = RELATORS[108];
export const INSCRIBER: Relator = RELATORS[109];
export const INSTRUMENTALIST: Relator = RELATORS[110];
export const INTERVIEWEE: Relator = RELATORS[111];
export const INTERVIEWER: Relator = RELATORS[112];
export const INVENTOR: Relator = RELATORS[113];
export const LABORATORY: Relator = RELATORS[114];
export const LABORATORY_DIRECTOR: Relator = RELATORS[115];
export const LANDSCAPE_ARCHITECT: Relator = RELATORS[116];
export const LEAD: Relator = RELATORS[117];
export const LENDER: Relator = RELATORS[118];
export const LIBELANT: Relator = RELATORS[119];
export const LIBELANT_APPELLANT: Relator = RELATORS[120];
export const LIBELANT_APPELLEE: Relator = RELATORS[121];
export const LIBELEE: Relator = RELATORS[122];
export const LIBELEE_APPELLANT: Relator = RELATORS[123];
export const LIBELEE_APPELLEE: Relator = RELATORS[124];
export const LIBRETTIST: Relator = RELATORS[125];
export const LICENSEE: Relator = RELATORS[126];
export const LICENSOR: Relator = RELATORS[127];
export const LIGHTING_DESIGNER: Relator = RELATORS[128];
export const LITHOGRAPHER: Relator = RELATORS[129];
export const LYRICIST: Relator = RELATORS[130];
export const MANUFACTURER: Relator = RELATORS[131];
export const MARBLER: Relator = RELATORS[132];
export const MARKUP_EDITOR: Relator = RELATORS[133];
export const METADATA_CONTACT: Relator = RELATORS[134];
export const METAL_ENGRAVER: Relator = RELATORS[135];
export const MODERATOR: Relator = RELATORS[136];
export const MONITOR: Relator = RELATORS[137];
export const MUSIC_COPYIST: Relator = RELATORS[138];
export const MUSICAL_DIRECTOR: Relator = RELATORS[139];
export const MUSICIAN: Relator = RELATORS[140];
export const NARRATOR: Relator = RELATORS[141];
export const OPPONENT: Relator = RELATORS[142];
export const ORGANIZER_OF_MEETING: Relator = RELATORS[143];
export const ORIGINATOR: Relator = RELATORS[144];
export const OTHER: Relator = RELATORS[145];
export const OWNER: Relator = RELATORS[146];
export const PAPERMAKER: Relator = RELATORS[147];
export const PATENT_APPLICANT: Relator = RELATORS[148];
export const PATENT_HOLDER: Relator = RELATORS[149];
export const PATRON: Relator = RELATORS[150];
export const PERFORMER: Relator = RELATORS[151];
export const PERMITTING_AGENCY: Relator = RELATORS[152];
export const PHOTOGRAPHER: Relator = RELATORS[153];
export const PLAINTIFF: Relator = RELATORS[154];
export const PLAINTIFF_APPELLANT: Relator = RELATORS[155];
export const PLAINTIFF_APPELLEE: Relator = RELATORS[156];
export const PLATEMAKER: Relator = RELATORS[157];
export const PRINTER: Relator = RELATORS[158];
export const PRINTER_OF_PLATES: Relator = RELATORS[159];
export const PRINTMAKER: Relator = RELATORS[160];
export const PROCESS_CONTACT: Relator = RELATORS[161];
export const PRODUCER: Relator = RELATORS[162];
export const PRODUCTION_MANAGER: Relator = RELATORS[163];
export const PRODUCTION_PERSONNEL: Relator = RELATORS[164];
export const PROGRAMMER: Relator = RELATORS[165];
export const PROJECT_DIRECTOR: Relator = RELATORS[166];
export const PROOFREADER: Relator = RELATORS[167];
export const PUBLICATION_PLACE: Relator = RELATORS[168];
export const PUBLISHER: Relator = RELATORS[169];
export const PUBLISHING_DIRECTOR: Relator = RELATORS[170];
export const PUPPETEER: Relator = RELATORS[171];
export const RECIPIENT: Relator = RELATORS[172];
export const RECORDING_ENGINEER: Relator = RELATORS[173];
export const REDACTOR: Relator = RELATORS[174];
export const RENDERER: Relator = RELATORS[175];
export const REPORTER: Relator = RELATORS[176];
export const REPOSITORY: Relator = RELATORS[177];
export const RESEARCH_TEAM_HEAD: Relator = RELATORS[178];
export const RESEARCH_TEAM_MEMBER: Relator = RELATORS[179];
export const RESEARCHER: Relator = RELATORS[180];
export const RESPONDENT: Relator = RELATORS[181];
export const RESPONDENT_APPELLANT: Relator = RELATORS[182];
export const RESPONDENT_APPELLEE: Relator = RELATORS[183];
export const RESPONSIBLE_PARTY: Relator = RELATORS[184];
export const RESTAGER: Relator = RELATORS[185];
export const REVIEWER: Relator = RELATORS[186];
export const RUBRICATOR: Relator = RELATORS[187];
export const SCENARIST: Relator = RELATORS[188];
export const SCIENTIFIC_ADVISOR: Relator = RELATORS[189];
export const SCRIBE: Relator = RELATORS[190];
export const SCULPTOR: Relator = RELATORS[191];
export const SECOND_PARTY: Relator = RELATORS[192];
export const SECRETARY: Relator = RELATORS[193];
export const SET_DESIGNER: Relator = RELATORS[194];
export const SIGNER: Relator = RELATORS[195];
export const SINGER: Relator = RELATORS[196];
export const SOUND_DESIGNER: Relator = RELATORS[197];
export const SPEAKER: Relator = RELATORS[198];
export const SPONSOR: Relator = RELATORS[199];
export const STAGE_MANAGER: Relator = RELATORS[200];
export const STANDARDS_BODY: Relator = RELATORS[201];
export const STEREOTYPER: Relator = RELATORS[202];
export const STORYTELLER: Relator = RELATORS[203];
export const SUPPORTING_HOST: Relator = RELATORS[204];
export const SURVEYOR: Relator = RELATORS[205];
export const TEACHER: Relator = RELATORS[206];
export const TECHNICAL_DIRECTOR: Relator = RELATORS[207];
export const THESIS_ADVISOR: Relator = RELATORS[208];
export const TRANSCRIBER: Relator = RELATORS[209];
export const TRANSLATOR: Relator = RELATORS[210];
export const TYPE_DESIGNER: Relator = RELATORS[211];
export const TYPOGRAPHER: Relator = RELATORS[212];
export const UNIVERSITY_PLACE: Relator = RELATORS[213];
export const VIDEOGRAPHER: Relator = RELATORS[214];
export const VOCALIST: Relator = RELATORS[215];
export const WITNESS: Relator = RELATORS[216];
export const WOOD_ENGRAVER: Relator = RELATORS[217];
export const WOODCUTTER: Relator = RELATORS[218];
export const WRITER_OF_ACCOMPANYING_MATERIAL: Relator = RELATORS[219];
