// 本文件由 cases/epub-metadata/prepare.mjs 的上游注释所述来源机械生成：
// 源 = modules/book/src/main/java/me/ag2s/epublib/domain/Relator.java
// 提取规则：按源码声明顺序取 `NAME("code", "Name")`，得到 Java values() 的同序数组。勿手改。

export class Relator {
  private readonly codeValue: string;
  private readonly nameValue: string;

  constructor(code: string, name: string) {
    this.codeValue = code;
    this.nameValue = name;
  }

  getCode(): string {
    return this.codeValue;
  }

  getName(): string {
    return this.nameValue;
  }

  static values(): Relator[] {
    return RELATOR_VALUES;
  }

  // Java: relator.getCode().equalsIgnoreCase(code)，逐个 values() 命中即返回，未命中返 null。
  static byCode(code: string | null): Relator | null {
    for (const relator of RELATOR_VALUES) {
      if (equalsIgnoreCase(relator.getCode(), code)) {
        return relator;
      }
    }
    return null;
  }
}

// java.lang.String.equalsIgnoreCase 的逐字符语义：先原样，再 toUpperCase，再 toLowerCase(upper)。
function equalsIgnoreCase(left: string, right: string | null): boolean {
  if (left === (right === null ? null : right)) {
    return true;
  }
  if (right === null || left.length !== right.length) {
    return false;
  }
  for (let i = 0; i < left.length; i++) {
    const c1: string = left.charAt(i);
    const c2: string = right.charAt(i);
    if (c1 === c2) {
      continue;
    }
    const u1: string = c1.toUpperCase();
    const u2: string = c2.toUpperCase();
    if (u1 === u2) {
      continue;
    }
    if (u1.toLowerCase() === u2.toLowerCase()) {
      continue;
    }
    return false;
  }
  return true;
}

const RELATOR_VALUES: Relator[] = [];

function relator(code: string, name: string): Relator {
  const created: Relator = new Relator(code, name);
  RELATOR_VALUES.push(created);
  return created;
}

export const RELATOR_ACTOR: Relator = relator("act", "Actor");
export const RELATOR_ADAPTER: Relator = relator("adp", "Adapter");
export const RELATOR_ANALYST: Relator = relator("anl", "Analyst");
export const RELATOR_ANIMATOR: Relator = relator("anm", "Animator");
export const RELATOR_ANNOTATOR: Relator = relator("ann", "Annotator");
export const RELATOR_APPLICANT: Relator = relator("app", "Applicant");
export const RELATOR_ARCHITECT: Relator = relator("arc", "Architect");
export const RELATOR_ARRANGER: Relator = relator("arr", "Arranger");
export const RELATOR_ART_COPYIST: Relator = relator("acp", "Art copyist");
export const RELATOR_ARTIST: Relator = relator("art", "Artist");
export const RELATOR_ARTISTIC_DIRECTOR: Relator = relator("ard", "Artistic director");
export const RELATOR_ASSIGNEE: Relator = relator("asg", "Assignee");
export const RELATOR_ASSOCIATED_NAME: Relator = relator("asn", "Associated name");
export const RELATOR_ATTRIBUTED_NAME: Relator = relator("att", "Attributed name");
export const RELATOR_AUCTIONEER: Relator = relator("auc", "Auctioneer");
export const RELATOR_AUTHOR: Relator = relator("aut", "Author");
export const RELATOR_AUTHOR_IN_QUOTATIONS_OR_TEXT_EXTRACTS: Relator = relator("aqt", "Author in quotations or text extracts");
export const RELATOR_AUTHOR_OF_AFTERWORD_COLOPHON_ETC: Relator = relator("aft", "Author of afterword, colophon, etc.");
export const RELATOR_AUTHOR_OF_DIALOG: Relator = relator("aud", "Author of dialog");
export const RELATOR_AUTHOR_OF_INTRODUCTION_ETC: Relator = relator("aui", "Author of introduction, etc.");
export const RELATOR_AUTHOR_OF_SCREENPLAY_ETC: Relator = relator("aus", "Author of screenplay, etc.");
export const RELATOR_BIBLIOGRAPHIC_ANTECEDENT: Relator = relator("ant", "Bibliographic antecedent");
export const RELATOR_BINDER: Relator = relator("bnd", "Binder");
export const RELATOR_BINDING_DESIGNER: Relator = relator("bdd", "Binding designer");
export const RELATOR_BLURB_WRITER: Relator = relator("blw", "Blurb writer");
export const RELATOR_BOOK_DESIGNER: Relator = relator("bkd", "Book designer");
export const RELATOR_BOOK_PRODUCER: Relator = relator("bkp", "Book producer");
export const RELATOR_BOOKJACKET_DESIGNER: Relator = relator("bjd", "Bookjacket designer");
export const RELATOR_BOOKPLATE_DESIGNER: Relator = relator("bpd", "Bookplate designer");
export const RELATOR_BOOKSELLER: Relator = relator("bsl", "Bookseller");
export const RELATOR_CALLIGRAPHER: Relator = relator("cll", "Calligrapher");
export const RELATOR_CARTOGRAPHER: Relator = relator("ctg", "Cartographer");
export const RELATOR_CENSOR: Relator = relator("cns", "Censor");
export const RELATOR_CHOREOGRAPHER: Relator = relator("chr", "Choreographer");
export const RELATOR_CINEMATOGRAPHER: Relator = relator("cng", "Cinematographer");
export const RELATOR_CLIENT: Relator = relator("cli", "Client");
export const RELATOR_COLLABORATOR: Relator = relator("clb", "Collaborator");
export const RELATOR_COLLECTOR: Relator = relator("col", "Collector");
export const RELATOR_COLLOTYPER: Relator = relator("clt", "Collotyper");
export const RELATOR_COLORIST: Relator = relator("clr", "Colorist");
export const RELATOR_COMMENTATOR: Relator = relator("cmm", "Commentator");
export const RELATOR_COMMENTATOR_FOR_WRITTEN_TEXT: Relator = relator("cwt", "Commentator for written text");
export const RELATOR_COMPILER: Relator = relator("com", "Compiler");
export const RELATOR_COMPLAINANT: Relator = relator("cpl", "Complainant");
export const RELATOR_COMPLAINANT_APPELLANT: Relator = relator("cpt", "Complainant-appellant");
export const RELATOR_COMPLAINANT_APPELLEE: Relator = relator("cpe", "Complainant-appellee");
export const RELATOR_COMPOSER: Relator = relator("cmp", "Composer");
export const RELATOR_COMPOSITOR: Relator = relator("cmt", "Compositor");
export const RELATOR_CONCEPTOR: Relator = relator("ccp", "Conceptor");
export const RELATOR_CONDUCTOR: Relator = relator("cnd", "Conductor");
export const RELATOR_CONSERVATOR: Relator = relator("con", "Conservator");
export const RELATOR_CONSULTANT: Relator = relator("csl", "Consultant");
export const RELATOR_CONSULTANT_TO_A_PROJECT: Relator = relator("csp", "Consultant to a project");
export const RELATOR_CONTESTANT: Relator = relator("cos", "Contestant");
export const RELATOR_CONTESTANT_APPELLANT: Relator = relator("cot", "Contestant-appellant");
export const RELATOR_CONTESTANT_APPELLEE: Relator = relator("coe", "Contestant-appellee");
export const RELATOR_CONTESTEE: Relator = relator("cts", "Contestee");
export const RELATOR_CONTESTEE_APPELLANT: Relator = relator("ctt", "Contestee-appellant");
export const RELATOR_CONTESTEE_APPELLEE: Relator = relator("cte", "Contestee-appellee");
export const RELATOR_CONTRACTOR: Relator = relator("ctr", "Contractor");
export const RELATOR_CONTRIBUTOR: Relator = relator("ctb", "Contributor");
export const RELATOR_COPYRIGHT_CLAIMANT: Relator = relator("cpc", "Copyright claimant");
export const RELATOR_COPYRIGHT_HOLDER: Relator = relator("cph", "Copyright holder");
export const RELATOR_CORRECTOR: Relator = relator("crr", "Corrector");
export const RELATOR_CORRESPONDENT: Relator = relator("crp", "Correspondent");
export const RELATOR_COSTUME_DESIGNER: Relator = relator("cst", "Costume designer");
export const RELATOR_COVER_DESIGNER: Relator = relator("cov", "Cover designer");
export const RELATOR_CREATOR: Relator = relator("cre", "Creator");
export const RELATOR_CURATOR_OF_AN_EXHIBITION: Relator = relator("cur", "Curator of an exhibition");
export const RELATOR_DANCER: Relator = relator("dnc", "Dancer");
export const RELATOR_DATA_CONTRIBUTOR: Relator = relator("dtc", "Data contributor");
export const RELATOR_DATA_MANAGER: Relator = relator("dtm", "Data manager");
export const RELATOR_DEDICATEE: Relator = relator("dte", "Dedicatee");
export const RELATOR_DEDICATOR: Relator = relator("dto", "Dedicator");
export const RELATOR_DEFENDANT: Relator = relator("dfd", "Defendant");
export const RELATOR_DEFENDANT_APPELLANT: Relator = relator("dft", "Defendant-appellant");
export const RELATOR_DEFENDANT_APPELLEE: Relator = relator("dfe", "Defendant-appellee");
export const RELATOR_DEGREE_GRANTOR: Relator = relator("dgg", "Degree grantor");
export const RELATOR_DELINEATOR: Relator = relator("dln", "Delineator");
export const RELATOR_DEPICTED: Relator = relator("dpc", "Depicted");
export const RELATOR_DEPOSITOR: Relator = relator("dpt", "Depositor");
export const RELATOR_DESIGNER: Relator = relator("dsr", "Designer");
export const RELATOR_DIRECTOR: Relator = relator("drt", "Director");
export const RELATOR_DISSERTANT: Relator = relator("dis", "Dissertant");
export const RELATOR_DISTRIBUTION_PLACE: Relator = relator("dbp", "Distribution place");
export const RELATOR_DISTRIBUTOR: Relator = relator("dst", "Distributor");
export const RELATOR_DONOR: Relator = relator("dnr", "Donor");
export const RELATOR_DRAFTSMAN: Relator = relator("drm", "Draftsman");
export const RELATOR_DUBIOUS_AUTHOR: Relator = relator("dub", "Dubious author");
export const RELATOR_EDITOR: Relator = relator("edt", "Editor");
export const RELATOR_ELECTRICIAN: Relator = relator("elg", "Electrician");
export const RELATOR_ELECTROTYPER: Relator = relator("elt", "Electrotyper");
export const RELATOR_ENGINEER: Relator = relator("eng", "Engineer");
export const RELATOR_ENGRAVER: Relator = relator("egr", "Engraver");
export const RELATOR_ETCHER: Relator = relator("etr", "Etcher");
export const RELATOR_EVENT_PLACE: Relator = relator("evp", "Event place");
export const RELATOR_EXPERT: Relator = relator("exp", "Expert");
export const RELATOR_FACSIMILIST: Relator = relator("fac", "Facsimilist");
export const RELATOR_FIELD_DIRECTOR: Relator = relator("fld", "Field director");
export const RELATOR_FILM_EDITOR: Relator = relator("flm", "Film editor");
export const RELATOR_FIRST_PARTY: Relator = relator("fpy", "First party");
export const RELATOR_FORGER: Relator = relator("frg", "Forger");
export const RELATOR_FORMER_OWNER: Relator = relator("fmo", "Former owner");
export const RELATOR_FUNDER: Relator = relator("fnd", "Funder");
export const RELATOR_GEOGRAPHIC_INFORMATION_SPECIALIST: Relator = relator("gis", "Geographic information specialist");
export const RELATOR_HONOREE: Relator = relator("hnr", "Honoree");
export const RELATOR_HOST: Relator = relator("hst", "Host");
export const RELATOR_ILLUMINATOR: Relator = relator("ilu", "Illuminator");
export const RELATOR_ILLUSTRATOR: Relator = relator("ill", "Illustrator");
export const RELATOR_INSCRIBER: Relator = relator("ins", "Inscriber");
export const RELATOR_INSTRUMENTALIST: Relator = relator("itr", "Instrumentalist");
export const RELATOR_INTERVIEWEE: Relator = relator("ive", "Interviewee");
export const RELATOR_INTERVIEWER: Relator = relator("ivr", "Interviewer");
export const RELATOR_INVENTOR: Relator = relator("inv", "Inventor");
export const RELATOR_LABORATORY: Relator = relator("lbr", "Laboratory");
export const RELATOR_LABORATORY_DIRECTOR: Relator = relator("ldr", "Laboratory director");
export const RELATOR_LANDSCAPE_ARCHITECT: Relator = relator("lsa", "Landscape architect");
export const RELATOR_LEAD: Relator = relator("led", "Lead");
export const RELATOR_LENDER: Relator = relator("len", "Lender");
export const RELATOR_LIBELANT: Relator = relator("lil", "Libelant");
export const RELATOR_LIBELANT_APPELLANT: Relator = relator("lit", "Libelant-appellant");
export const RELATOR_LIBELANT_APPELLEE: Relator = relator("lie", "Libelant-appellee");
export const RELATOR_LIBELEE: Relator = relator("lel", "Libelee");
export const RELATOR_LIBELEE_APPELLANT: Relator = relator("let", "Libelee-appellant");
export const RELATOR_LIBELEE_APPELLEE: Relator = relator("lee", "Libelee-appellee");
export const RELATOR_LIBRETTIST: Relator = relator("lbt", "Librettist");
export const RELATOR_LICENSEE: Relator = relator("lse", "Licensee");
export const RELATOR_LICENSOR: Relator = relator("lso", "Licensor");
export const RELATOR_LIGHTING_DESIGNER: Relator = relator("lgd", "Lighting designer");
export const RELATOR_LITHOGRAPHER: Relator = relator("ltg", "Lithographer");
export const RELATOR_LYRICIST: Relator = relator("lyr", "Lyricist");
export const RELATOR_MANUFACTURER: Relator = relator("mfr", "Manufacturer");
export const RELATOR_MARBLER: Relator = relator("mrb", "Marbler");
export const RELATOR_MARKUP_EDITOR: Relator = relator("mrk", "Markup editor");
export const RELATOR_METADATA_CONTACT: Relator = relator("mdc", "Metadata contact");
export const RELATOR_METAL_ENGRAVER: Relator = relator("mte", "Metal-engraver");
export const RELATOR_MODERATOR: Relator = relator("mod", "Moderator");
export const RELATOR_MONITOR: Relator = relator("mon", "Monitor");
export const RELATOR_MUSIC_COPYIST: Relator = relator("mcp", "Music copyist");
export const RELATOR_MUSICAL_DIRECTOR: Relator = relator("msd", "Musical director");
export const RELATOR_MUSICIAN: Relator = relator("mus", "Musician");
export const RELATOR_NARRATOR: Relator = relator("nrt", "Narrator");
export const RELATOR_OPPONENT: Relator = relator("opn", "Opponent");
export const RELATOR_ORGANIZER_OF_MEETING: Relator = relator("orm", "Organizer of meeting");
export const RELATOR_ORIGINATOR: Relator = relator("org", "Originator");
export const RELATOR_OTHER: Relator = relator("oth", "Other");
export const RELATOR_OWNER: Relator = relator("own", "Owner");
export const RELATOR_PAPERMAKER: Relator = relator("ppm", "Papermaker");
export const RELATOR_PATENT_APPLICANT: Relator = relator("pta", "Patent applicant");
export const RELATOR_PATENT_HOLDER: Relator = relator("pth", "Patent holder");
export const RELATOR_PATRON: Relator = relator("pat", "Patron");
export const RELATOR_PERFORMER: Relator = relator("prf", "Performer");
export const RELATOR_PERMITTING_AGENCY: Relator = relator("pma", "Permitting agency");
export const RELATOR_PHOTOGRAPHER: Relator = relator("pht", "Photographer");
export const RELATOR_PLAINTIFF: Relator = relator("ptf", "Plaintiff");
export const RELATOR_PLAINTIFF_APPELLANT: Relator = relator("ptt", "Plaintiff-appellant");
export const RELATOR_PLAINTIFF_APPELLEE: Relator = relator("pte", "Plaintiff-appellee");
export const RELATOR_PLATEMAKER: Relator = relator("plt", "Platemaker");
export const RELATOR_PRINTER: Relator = relator("prt", "Printer");
export const RELATOR_PRINTER_OF_PLATES: Relator = relator("pop", "Printer of plates");
export const RELATOR_PRINTMAKER: Relator = relator("prm", "Printmaker");
export const RELATOR_PROCESS_CONTACT: Relator = relator("prc", "Process contact");
export const RELATOR_PRODUCER: Relator = relator("pro", "Producer");
export const RELATOR_PRODUCTION_MANAGER: Relator = relator("pmn", "Production manager");
export const RELATOR_PRODUCTION_PERSONNEL: Relator = relator("prd", "Production personnel");
export const RELATOR_PROGRAMMER: Relator = relator("prg", "Programmer");
export const RELATOR_PROJECT_DIRECTOR: Relator = relator("pdr", "Project director");
export const RELATOR_PROOFREADER: Relator = relator("pfr", "Proofreader");
export const RELATOR_PUBLICATION_PLACE: Relator = relator("pup", "Publication place");
export const RELATOR_PUBLISHER: Relator = relator("pbl", "Publisher");
export const RELATOR_PUBLISHING_DIRECTOR: Relator = relator("pbd", "Publishing director");
export const RELATOR_PUPPETEER: Relator = relator("ppt", "Puppeteer");
export const RELATOR_RECIPIENT: Relator = relator("rcp", "Recipient");
export const RELATOR_RECORDING_ENGINEER: Relator = relator("rce", "Recording engineer");
export const RELATOR_REDACTOR: Relator = relator("red", "Redactor");
export const RELATOR_RENDERER: Relator = relator("ren", "Renderer");
export const RELATOR_REPORTER: Relator = relator("rpt", "Reporter");
export const RELATOR_REPOSITORY: Relator = relator("rps", "Repository");
export const RELATOR_RESEARCH_TEAM_HEAD: Relator = relator("rth", "Research team head");
export const RELATOR_RESEARCH_TEAM_MEMBER: Relator = relator("rtm", "Research team member");
export const RELATOR_RESEARCHER: Relator = relator("res", "Researcher");
export const RELATOR_RESPONDENT: Relator = relator("rsp", "Respondent");
export const RELATOR_RESPONDENT_APPELLANT: Relator = relator("rst", "Respondent-appellant");
export const RELATOR_RESPONDENT_APPELLEE: Relator = relator("rse", "Respondent-appellee");
export const RELATOR_RESPONSIBLE_PARTY: Relator = relator("rpy", "Responsible party");
export const RELATOR_RESTAGER: Relator = relator("rsg", "Restager");
export const RELATOR_REVIEWER: Relator = relator("rev", "Reviewer");
export const RELATOR_RUBRICATOR: Relator = relator("rbr", "Rubricator");
export const RELATOR_SCENARIST: Relator = relator("sce", "Scenarist");
export const RELATOR_SCIENTIFIC_ADVISOR: Relator = relator("sad", "Scientific advisor");
export const RELATOR_SCRIBE: Relator = relator("scr", "Scribe");
export const RELATOR_SCULPTOR: Relator = relator("scl", "Sculptor");
export const RELATOR_SECOND_PARTY: Relator = relator("spy", "Second party");
export const RELATOR_SECRETARY: Relator = relator("sec", "Secretary");
export const RELATOR_SET_DESIGNER: Relator = relator("std", "Set designer");
export const RELATOR_SIGNER: Relator = relator("sgn", "Signer");
export const RELATOR_SINGER: Relator = relator("sng", "Singer");
export const RELATOR_SOUND_DESIGNER: Relator = relator("sds", "Sound designer");
export const RELATOR_SPEAKER: Relator = relator("spk", "Speaker");
export const RELATOR_SPONSOR: Relator = relator("spn", "Sponsor");
export const RELATOR_STAGE_MANAGER: Relator = relator("stm", "Stage manager");
export const RELATOR_STANDARDS_BODY: Relator = relator("stn", "Standards body");
export const RELATOR_STEREOTYPER: Relator = relator("str", "Stereotyper");
export const RELATOR_STORYTELLER: Relator = relator("stl", "Storyteller");
export const RELATOR_SUPPORTING_HOST: Relator = relator("sht", "Supporting host");
export const RELATOR_SURVEYOR: Relator = relator("srv", "Surveyor");
export const RELATOR_TEACHER: Relator = relator("tch", "Teacher");
export const RELATOR_TECHNICAL_DIRECTOR: Relator = relator("tcd", "Technical director");
export const RELATOR_THESIS_ADVISOR: Relator = relator("ths", "Thesis advisor");
export const RELATOR_TRANSCRIBER: Relator = relator("trc", "Transcriber");
export const RELATOR_TRANSLATOR: Relator = relator("trl", "Translator");
export const RELATOR_TYPE_DESIGNER: Relator = relator("tyd", "Type designer");
export const RELATOR_TYPOGRAPHER: Relator = relator("tyg", "Typographer");
export const RELATOR_UNIVERSITY_PLACE: Relator = relator("uvp", "University place");
export const RELATOR_VIDEOGRAPHER: Relator = relator("vdg", "Videographer");
export const RELATOR_VOCALIST: Relator = relator("voc", "Vocalist");
export const RELATOR_WITNESS: Relator = relator("wit", "Witness");
export const RELATOR_WOOD_ENGRAVER: Relator = relator("wde", "Wood-engraver");
export const RELATOR_WOODCUTTER: Relator = relator("wdc", "Woodcutter");
export const RELATOR_WRITER_OF_ACCOMPANYING_MATERIAL: Relator = relator("wam", "Writer of accompanying material");
