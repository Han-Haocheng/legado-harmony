// 转写自 modules/book/src/main/java/me/ag2s/epublib/domain/Relator.java：220 个 MARC relator 常量（源码顺序）；
// 全表行为已由 cases/epub-metadata 17 项 golden 覆盖；本文件供 Author.setRole/byCode 消费（同一上游 1:1 面）。

export class Relator {
  private readonly code: string;
  private readonly name: string;

  private constructor(code: string, name: string) {
    this.code = code;
    this.name = name;
  }

  static readonly ACTOR: Relator = new Relator("act", "Actor");
  static readonly ADAPTER: Relator = new Relator("adp", "Adapter");
  static readonly ANALYST: Relator = new Relator("anl", "Analyst");
  static readonly ANIMATOR: Relator = new Relator("anm", "Animator");
  static readonly ANNOTATOR: Relator = new Relator("ann", "Annotator");
  static readonly APPLICANT: Relator = new Relator("app", "Applicant");
  static readonly ARCHITECT: Relator = new Relator("arc", "Architect");
  static readonly ARRANGER: Relator = new Relator("arr", "Arranger");
  static readonly ART_COPYIST: Relator = new Relator("acp", "Art copyist");
  static readonly ARTIST: Relator = new Relator("art", "Artist");
  static readonly ARTISTIC_DIRECTOR: Relator = new Relator("ard", "Artistic director");
  static readonly ASSIGNEE: Relator = new Relator("asg", "Assignee");
  static readonly ASSOCIATED_NAME: Relator = new Relator("asn", "Associated name");
  static readonly ATTRIBUTED_NAME: Relator = new Relator("att", "Attributed name");
  static readonly AUCTIONEER: Relator = new Relator("auc", "Auctioneer");
  static readonly AUTHOR: Relator = new Relator("aut", "Author");
  static readonly AUTHOR_IN_QUOTATIONS_OR_TEXT_EXTRACTS: Relator = new Relator("aqt", "Author in quotations or text extracts");
  static readonly AUTHOR_OF_AFTERWORD_COLOPHON_ETC: Relator = new Relator("aft", "Author of afterword, colophon, etc.");
  static readonly AUTHOR_OF_DIALOG: Relator = new Relator("aud", "Author of dialog");
  static readonly AUTHOR_OF_INTRODUCTION_ETC: Relator = new Relator("aui", "Author of introduction, etc.");
  static readonly AUTHOR_OF_SCREENPLAY_ETC: Relator = new Relator("aus", "Author of screenplay, etc.");
  static readonly BIBLIOGRAPHIC_ANTECEDENT: Relator = new Relator("ant", "Bibliographic antecedent");
  static readonly BINDER: Relator = new Relator("bnd", "Binder");
  static readonly BINDING_DESIGNER: Relator = new Relator("bdd", "Binding designer");
  static readonly BLURB_WRITER: Relator = new Relator("blw", "Blurb writer");
  static readonly BOOK_DESIGNER: Relator = new Relator("bkd", "Book designer");
  static readonly BOOK_PRODUCER: Relator = new Relator("bkp", "Book producer");
  static readonly BOOKJACKET_DESIGNER: Relator = new Relator("bjd", "Bookjacket designer");
  static readonly BOOKPLATE_DESIGNER: Relator = new Relator("bpd", "Bookplate designer");
  static readonly BOOKSELLER: Relator = new Relator("bsl", "Bookseller");
  static readonly CALLIGRAPHER: Relator = new Relator("cll", "Calligrapher");
  static readonly CARTOGRAPHER: Relator = new Relator("ctg", "Cartographer");
  static readonly CENSOR: Relator = new Relator("cns", "Censor");
  static readonly CHOREOGRAPHER: Relator = new Relator("chr", "Choreographer");
  static readonly CINEMATOGRAPHER: Relator = new Relator("cng", "Cinematographer");
  static readonly CLIENT: Relator = new Relator("cli", "Client");
  static readonly COLLABORATOR: Relator = new Relator("clb", "Collaborator");
  static readonly COLLECTOR: Relator = new Relator("col", "Collector");
  static readonly COLLOTYPER: Relator = new Relator("clt", "Collotyper");
  static readonly COLORIST: Relator = new Relator("clr", "Colorist");
  static readonly COMMENTATOR: Relator = new Relator("cmm", "Commentator");
  static readonly COMMENTATOR_FOR_WRITTEN_TEXT: Relator = new Relator("cwt", "Commentator for written text");
  static readonly COMPILER: Relator = new Relator("com", "Compiler");
  static readonly COMPLAINANT: Relator = new Relator("cpl", "Complainant");
  static readonly COMPLAINANT_APPELLANT: Relator = new Relator("cpt", "Complainant-appellant");
  static readonly COMPLAINANT_APPELLEE: Relator = new Relator("cpe", "Complainant-appellee");
  static readonly COMPOSER: Relator = new Relator("cmp", "Composer");
  static readonly COMPOSITOR: Relator = new Relator("cmt", "Compositor");
  static readonly CONCEPTOR: Relator = new Relator("ccp", "Conceptor");
  static readonly CONDUCTOR: Relator = new Relator("cnd", "Conductor");
  static readonly CONSERVATOR: Relator = new Relator("con", "Conservator");
  static readonly CONSULTANT: Relator = new Relator("csl", "Consultant");
  static readonly CONSULTANT_TO_A_PROJECT: Relator = new Relator("csp", "Consultant to a project");
  static readonly CONTESTANT: Relator = new Relator("cos", "Contestant");
  static readonly CONTESTANT_APPELLANT: Relator = new Relator("cot", "Contestant-appellant");
  static readonly CONTESTANT_APPELLEE: Relator = new Relator("coe", "Contestant-appellee");
  static readonly CONTESTEE: Relator = new Relator("cts", "Contestee");
  static readonly CONTESTEE_APPELLANT: Relator = new Relator("ctt", "Contestee-appellant");
  static readonly CONTESTEE_APPELLEE: Relator = new Relator("cte", "Contestee-appellee");
  static readonly CONTRACTOR: Relator = new Relator("ctr", "Contractor");
  static readonly CONTRIBUTOR: Relator = new Relator("ctb", "Contributor");
  static readonly COPYRIGHT_CLAIMANT: Relator = new Relator("cpc", "Copyright claimant");
  static readonly COPYRIGHT_HOLDER: Relator = new Relator("cph", "Copyright holder");
  static readonly CORRECTOR: Relator = new Relator("crr", "Corrector");
  static readonly CORRESPONDENT: Relator = new Relator("crp", "Correspondent");
  static readonly COSTUME_DESIGNER: Relator = new Relator("cst", "Costume designer");
  static readonly COVER_DESIGNER: Relator = new Relator("cov", "Cover designer");
  static readonly CREATOR: Relator = new Relator("cre", "Creator");
  static readonly CURATOR_OF_AN_EXHIBITION: Relator = new Relator("cur", "Curator of an exhibition");
  static readonly DANCER: Relator = new Relator("dnc", "Dancer");
  static readonly DATA_CONTRIBUTOR: Relator = new Relator("dtc", "Data contributor");
  static readonly DATA_MANAGER: Relator = new Relator("dtm", "Data manager");
  static readonly DEDICATEE: Relator = new Relator("dte", "Dedicatee");
  static readonly DEDICATOR: Relator = new Relator("dto", "Dedicator");
  static readonly DEFENDANT: Relator = new Relator("dfd", "Defendant");
  static readonly DEFENDANT_APPELLANT: Relator = new Relator("dft", "Defendant-appellant");
  static readonly DEFENDANT_APPELLEE: Relator = new Relator("dfe", "Defendant-appellee");
  static readonly DEGREE_GRANTOR: Relator = new Relator("dgg", "Degree grantor");
  static readonly DELINEATOR: Relator = new Relator("dln", "Delineator");
  static readonly DEPICTED: Relator = new Relator("dpc", "Depicted");
  static readonly DEPOSITOR: Relator = new Relator("dpt", "Depositor");
  static readonly DESIGNER: Relator = new Relator("dsr", "Designer");
  static readonly DIRECTOR: Relator = new Relator("drt", "Director");
  static readonly DISSERTANT: Relator = new Relator("dis", "Dissertant");
  static readonly DISTRIBUTION_PLACE: Relator = new Relator("dbp", "Distribution place");
  static readonly DISTRIBUTOR: Relator = new Relator("dst", "Distributor");
  static readonly DONOR: Relator = new Relator("dnr", "Donor");
  static readonly DRAFTSMAN: Relator = new Relator("drm", "Draftsman");
  static readonly DUBIOUS_AUTHOR: Relator = new Relator("dub", "Dubious author");
  static readonly EDITOR: Relator = new Relator("edt", "Editor");
  static readonly ELECTRICIAN: Relator = new Relator("elg", "Electrician");
  static readonly ELECTROTYPER: Relator = new Relator("elt", "Electrotyper");
  static readonly ENGINEER: Relator = new Relator("eng", "Engineer");
  static readonly ENGRAVER: Relator = new Relator("egr", "Engraver");
  static readonly ETCHER: Relator = new Relator("etr", "Etcher");
  static readonly EVENT_PLACE: Relator = new Relator("evp", "Event place");
  static readonly EXPERT: Relator = new Relator("exp", "Expert");
  static readonly FACSIMILIST: Relator = new Relator("fac", "Facsimilist");
  static readonly FIELD_DIRECTOR: Relator = new Relator("fld", "Field director");
  static readonly FILM_EDITOR: Relator = new Relator("flm", "Film editor");
  static readonly FIRST_PARTY: Relator = new Relator("fpy", "First party");
  static readonly FORGER: Relator = new Relator("frg", "Forger");
  static readonly FORMER_OWNER: Relator = new Relator("fmo", "Former owner");
  static readonly FUNDER: Relator = new Relator("fnd", "Funder");
  static readonly GEOGRAPHIC_INFORMATION_SPECIALIST: Relator = new Relator("gis", "Geographic information specialist");
  static readonly HONOREE: Relator = new Relator("hnr", "Honoree");
  static readonly HOST: Relator = new Relator("hst", "Host");
  static readonly ILLUMINATOR: Relator = new Relator("ilu", "Illuminator");
  static readonly ILLUSTRATOR: Relator = new Relator("ill", "Illustrator");
  static readonly INSCRIBER: Relator = new Relator("ins", "Inscriber");
  static readonly INSTRUMENTALIST: Relator = new Relator("itr", "Instrumentalist");
  static readonly INTERVIEWEE: Relator = new Relator("ive", "Interviewee");
  static readonly INTERVIEWER: Relator = new Relator("ivr", "Interviewer");
  static readonly INVENTOR: Relator = new Relator("inv", "Inventor");
  static readonly LABORATORY: Relator = new Relator("lbr", "Laboratory");
  static readonly LABORATORY_DIRECTOR: Relator = new Relator("ldr", "Laboratory director");
  static readonly LANDSCAPE_ARCHITECT: Relator = new Relator("lsa", "Landscape architect");
  static readonly LEAD: Relator = new Relator("led", "Lead");
  static readonly LENDER: Relator = new Relator("len", "Lender");
  static readonly LIBELANT: Relator = new Relator("lil", "Libelant");
  static readonly LIBELANT_APPELLANT: Relator = new Relator("lit", "Libelant-appellant");
  static readonly LIBELANT_APPELLEE: Relator = new Relator("lie", "Libelant-appellee");
  static readonly LIBELEE: Relator = new Relator("lel", "Libelee");
  static readonly LIBELEE_APPELLANT: Relator = new Relator("let", "Libelee-appellant");
  static readonly LIBELEE_APPELLEE: Relator = new Relator("lee", "Libelee-appellee");
  static readonly LIBRETTIST: Relator = new Relator("lbt", "Librettist");
  static readonly LICENSEE: Relator = new Relator("lse", "Licensee");
  static readonly LICENSOR: Relator = new Relator("lso", "Licensor");
  static readonly LIGHTING_DESIGNER: Relator = new Relator("lgd", "Lighting designer");
  static readonly LITHOGRAPHER: Relator = new Relator("ltg", "Lithographer");
  static readonly LYRICIST: Relator = new Relator("lyr", "Lyricist");
  static readonly MANUFACTURER: Relator = new Relator("mfr", "Manufacturer");
  static readonly MARBLER: Relator = new Relator("mrb", "Marbler");
  static readonly MARKUP_EDITOR: Relator = new Relator("mrk", "Markup editor");
  static readonly METADATA_CONTACT: Relator = new Relator("mdc", "Metadata contact");
  static readonly METAL_ENGRAVER: Relator = new Relator("mte", "Metal-engraver");
  static readonly MODERATOR: Relator = new Relator("mod", "Moderator");
  static readonly MONITOR: Relator = new Relator("mon", "Monitor");
  static readonly MUSIC_COPYIST: Relator = new Relator("mcp", "Music copyist");
  static readonly MUSICAL_DIRECTOR: Relator = new Relator("msd", "Musical director");
  static readonly MUSICIAN: Relator = new Relator("mus", "Musician");
  static readonly NARRATOR: Relator = new Relator("nrt", "Narrator");
  static readonly OPPONENT: Relator = new Relator("opn", "Opponent");
  static readonly ORGANIZER_OF_MEETING: Relator = new Relator("orm", "Organizer of meeting");
  static readonly ORIGINATOR: Relator = new Relator("org", "Originator");
  static readonly OTHER: Relator = new Relator("oth", "Other");
  static readonly OWNER: Relator = new Relator("own", "Owner");
  static readonly PAPERMAKER: Relator = new Relator("ppm", "Papermaker");
  static readonly PATENT_APPLICANT: Relator = new Relator("pta", "Patent applicant");
  static readonly PATENT_HOLDER: Relator = new Relator("pth", "Patent holder");
  static readonly PATRON: Relator = new Relator("pat", "Patron");
  static readonly PERFORMER: Relator = new Relator("prf", "Performer");
  static readonly PERMITTING_AGENCY: Relator = new Relator("pma", "Permitting agency");
  static readonly PHOTOGRAPHER: Relator = new Relator("pht", "Photographer");
  static readonly PLAINTIFF: Relator = new Relator("ptf", "Plaintiff");
  static readonly PLAINTIFF_APPELLANT: Relator = new Relator("ptt", "Plaintiff-appellant");
  static readonly PLAINTIFF_APPELLEE: Relator = new Relator("pte", "Plaintiff-appellee");
  static readonly PLATEMAKER: Relator = new Relator("plt", "Platemaker");
  static readonly PRINTER: Relator = new Relator("prt", "Printer");
  static readonly PRINTER_OF_PLATES: Relator = new Relator("pop", "Printer of plates");
  static readonly PRINTMAKER: Relator = new Relator("prm", "Printmaker");
  static readonly PROCESS_CONTACT: Relator = new Relator("prc", "Process contact");
  static readonly PRODUCER: Relator = new Relator("pro", "Producer");
  static readonly PRODUCTION_MANAGER: Relator = new Relator("pmn", "Production manager");
  static readonly PRODUCTION_PERSONNEL: Relator = new Relator("prd", "Production personnel");
  static readonly PROGRAMMER: Relator = new Relator("prg", "Programmer");
  static readonly PROJECT_DIRECTOR: Relator = new Relator("pdr", "Project director");
  static readonly PROOFREADER: Relator = new Relator("pfr", "Proofreader");
  static readonly PUBLICATION_PLACE: Relator = new Relator("pup", "Publication place");
  static readonly PUBLISHER: Relator = new Relator("pbl", "Publisher");
  static readonly PUBLISHING_DIRECTOR: Relator = new Relator("pbd", "Publishing director");
  static readonly PUPPETEER: Relator = new Relator("ppt", "Puppeteer");
  static readonly RECIPIENT: Relator = new Relator("rcp", "Recipient");
  static readonly RECORDING_ENGINEER: Relator = new Relator("rce", "Recording engineer");
  static readonly REDACTOR: Relator = new Relator("red", "Redactor");
  static readonly RENDERER: Relator = new Relator("ren", "Renderer");
  static readonly REPORTER: Relator = new Relator("rpt", "Reporter");
  static readonly REPOSITORY: Relator = new Relator("rps", "Repository");
  static readonly RESEARCH_TEAM_HEAD: Relator = new Relator("rth", "Research team head");
  static readonly RESEARCH_TEAM_MEMBER: Relator = new Relator("rtm", "Research team member");
  static readonly RESEARCHER: Relator = new Relator("res", "Researcher");
  static readonly RESPONDENT: Relator = new Relator("rsp", "Respondent");
  static readonly RESPONDENT_APPELLANT: Relator = new Relator("rst", "Respondent-appellant");
  static readonly RESPONDENT_APPELLEE: Relator = new Relator("rse", "Respondent-appellee");
  static readonly RESPONSIBLE_PARTY: Relator = new Relator("rpy", "Responsible party");
  static readonly RESTAGER: Relator = new Relator("rsg", "Restager");
  static readonly REVIEWER: Relator = new Relator("rev", "Reviewer");
  static readonly RUBRICATOR: Relator = new Relator("rbr", "Rubricator");
  static readonly SCENARIST: Relator = new Relator("sce", "Scenarist");
  static readonly SCIENTIFIC_ADVISOR: Relator = new Relator("sad", "Scientific advisor");
  static readonly SCRIBE: Relator = new Relator("scr", "Scribe");
  static readonly SCULPTOR: Relator = new Relator("scl", "Sculptor");
  static readonly SECOND_PARTY: Relator = new Relator("spy", "Second party");
  static readonly SECRETARY: Relator = new Relator("sec", "Secretary");
  static readonly SET_DESIGNER: Relator = new Relator("std", "Set designer");
  static readonly SIGNER: Relator = new Relator("sgn", "Signer");
  static readonly SINGER: Relator = new Relator("sng", "Singer");
  static readonly SOUND_DESIGNER: Relator = new Relator("sds", "Sound designer");
  static readonly SPEAKER: Relator = new Relator("spk", "Speaker");
  static readonly SPONSOR: Relator = new Relator("spn", "Sponsor");
  static readonly STAGE_MANAGER: Relator = new Relator("stm", "Stage manager");
  static readonly STANDARDS_BODY: Relator = new Relator("stn", "Standards body");
  static readonly STEREOTYPER: Relator = new Relator("str", "Stereotyper");
  static readonly STORYTELLER: Relator = new Relator("stl", "Storyteller");
  static readonly SUPPORTING_HOST: Relator = new Relator("sht", "Supporting host");
  static readonly SURVEYOR: Relator = new Relator("srv", "Surveyor");
  static readonly TEACHER: Relator = new Relator("tch", "Teacher");
  static readonly TECHNICAL_DIRECTOR: Relator = new Relator("tcd", "Technical director");
  static readonly THESIS_ADVISOR: Relator = new Relator("ths", "Thesis advisor");
  static readonly TRANSCRIBER: Relator = new Relator("trc", "Transcriber");
  static readonly TRANSLATOR: Relator = new Relator("trl", "Translator");
  static readonly TYPE_DESIGNER: Relator = new Relator("tyd", "Type designer");
  static readonly TYPOGRAPHER: Relator = new Relator("tyg", "Typographer");
  static readonly UNIVERSITY_PLACE: Relator = new Relator("uvp", "University place");
  static readonly VIDEOGRAPHER: Relator = new Relator("vdg", "Videographer");
  static readonly VOCALIST: Relator = new Relator("voc", "Vocalist");
  static readonly WITNESS: Relator = new Relator("wit", "Witness");
  static readonly WOOD_ENGRAVER: Relator = new Relator("wde", "Wood-engraver");
  static readonly WOODCUTTER: Relator = new Relator("wdc", "Woodcutter");
  static readonly WRITER_OF_ACCOMPANYING_MATERIAL: Relator = new Relator("wam", "Writer of accompanying material");

  private static readonly ALL: Relator[] = [
    Relator.ACTOR,
    Relator.ADAPTER,
    Relator.ANALYST,
    Relator.ANIMATOR,
    Relator.ANNOTATOR,
    Relator.APPLICANT,
    Relator.ARCHITECT,
    Relator.ARRANGER,
    Relator.ART_COPYIST,
    Relator.ARTIST,
    Relator.ARTISTIC_DIRECTOR,
    Relator.ASSIGNEE,
    Relator.ASSOCIATED_NAME,
    Relator.ATTRIBUTED_NAME,
    Relator.AUCTIONEER,
    Relator.AUTHOR,
    Relator.AUTHOR_IN_QUOTATIONS_OR_TEXT_EXTRACTS,
    Relator.AUTHOR_OF_AFTERWORD_COLOPHON_ETC,
    Relator.AUTHOR_OF_DIALOG,
    Relator.AUTHOR_OF_INTRODUCTION_ETC,
    Relator.AUTHOR_OF_SCREENPLAY_ETC,
    Relator.BIBLIOGRAPHIC_ANTECEDENT,
    Relator.BINDER,
    Relator.BINDING_DESIGNER,
    Relator.BLURB_WRITER,
    Relator.BOOK_DESIGNER,
    Relator.BOOK_PRODUCER,
    Relator.BOOKJACKET_DESIGNER,
    Relator.BOOKPLATE_DESIGNER,
    Relator.BOOKSELLER,
    Relator.CALLIGRAPHER,
    Relator.CARTOGRAPHER,
    Relator.CENSOR,
    Relator.CHOREOGRAPHER,
    Relator.CINEMATOGRAPHER,
    Relator.CLIENT,
    Relator.COLLABORATOR,
    Relator.COLLECTOR,
    Relator.COLLOTYPER,
    Relator.COLORIST,
    Relator.COMMENTATOR,
    Relator.COMMENTATOR_FOR_WRITTEN_TEXT,
    Relator.COMPILER,
    Relator.COMPLAINANT,
    Relator.COMPLAINANT_APPELLANT,
    Relator.COMPLAINANT_APPELLEE,
    Relator.COMPOSER,
    Relator.COMPOSITOR,
    Relator.CONCEPTOR,
    Relator.CONDUCTOR,
    Relator.CONSERVATOR,
    Relator.CONSULTANT,
    Relator.CONSULTANT_TO_A_PROJECT,
    Relator.CONTESTANT,
    Relator.CONTESTANT_APPELLANT,
    Relator.CONTESTANT_APPELLEE,
    Relator.CONTESTEE,
    Relator.CONTESTEE_APPELLANT,
    Relator.CONTESTEE_APPELLEE,
    Relator.CONTRACTOR,
    Relator.CONTRIBUTOR,
    Relator.COPYRIGHT_CLAIMANT,
    Relator.COPYRIGHT_HOLDER,
    Relator.CORRECTOR,
    Relator.CORRESPONDENT,
    Relator.COSTUME_DESIGNER,
    Relator.COVER_DESIGNER,
    Relator.CREATOR,
    Relator.CURATOR_OF_AN_EXHIBITION,
    Relator.DANCER,
    Relator.DATA_CONTRIBUTOR,
    Relator.DATA_MANAGER,
    Relator.DEDICATEE,
    Relator.DEDICATOR,
    Relator.DEFENDANT,
    Relator.DEFENDANT_APPELLANT,
    Relator.DEFENDANT_APPELLEE,
    Relator.DEGREE_GRANTOR,
    Relator.DELINEATOR,
    Relator.DEPICTED,
    Relator.DEPOSITOR,
    Relator.DESIGNER,
    Relator.DIRECTOR,
    Relator.DISSERTANT,
    Relator.DISTRIBUTION_PLACE,
    Relator.DISTRIBUTOR,
    Relator.DONOR,
    Relator.DRAFTSMAN,
    Relator.DUBIOUS_AUTHOR,
    Relator.EDITOR,
    Relator.ELECTRICIAN,
    Relator.ELECTROTYPER,
    Relator.ENGINEER,
    Relator.ENGRAVER,
    Relator.ETCHER,
    Relator.EVENT_PLACE,
    Relator.EXPERT,
    Relator.FACSIMILIST,
    Relator.FIELD_DIRECTOR,
    Relator.FILM_EDITOR,
    Relator.FIRST_PARTY,
    Relator.FORGER,
    Relator.FORMER_OWNER,
    Relator.FUNDER,
    Relator.GEOGRAPHIC_INFORMATION_SPECIALIST,
    Relator.HONOREE,
    Relator.HOST,
    Relator.ILLUMINATOR,
    Relator.ILLUSTRATOR,
    Relator.INSCRIBER,
    Relator.INSTRUMENTALIST,
    Relator.INTERVIEWEE,
    Relator.INTERVIEWER,
    Relator.INVENTOR,
    Relator.LABORATORY,
    Relator.LABORATORY_DIRECTOR,
    Relator.LANDSCAPE_ARCHITECT,
    Relator.LEAD,
    Relator.LENDER,
    Relator.LIBELANT,
    Relator.LIBELANT_APPELLANT,
    Relator.LIBELANT_APPELLEE,
    Relator.LIBELEE,
    Relator.LIBELEE_APPELLANT,
    Relator.LIBELEE_APPELLEE,
    Relator.LIBRETTIST,
    Relator.LICENSEE,
    Relator.LICENSOR,
    Relator.LIGHTING_DESIGNER,
    Relator.LITHOGRAPHER,
    Relator.LYRICIST,
    Relator.MANUFACTURER,
    Relator.MARBLER,
    Relator.MARKUP_EDITOR,
    Relator.METADATA_CONTACT,
    Relator.METAL_ENGRAVER,
    Relator.MODERATOR,
    Relator.MONITOR,
    Relator.MUSIC_COPYIST,
    Relator.MUSICAL_DIRECTOR,
    Relator.MUSICIAN,
    Relator.NARRATOR,
    Relator.OPPONENT,
    Relator.ORGANIZER_OF_MEETING,
    Relator.ORIGINATOR,
    Relator.OTHER,
    Relator.OWNER,
    Relator.PAPERMAKER,
    Relator.PATENT_APPLICANT,
    Relator.PATENT_HOLDER,
    Relator.PATRON,
    Relator.PERFORMER,
    Relator.PERMITTING_AGENCY,
    Relator.PHOTOGRAPHER,
    Relator.PLAINTIFF,
    Relator.PLAINTIFF_APPELLANT,
    Relator.PLAINTIFF_APPELLEE,
    Relator.PLATEMAKER,
    Relator.PRINTER,
    Relator.PRINTER_OF_PLATES,
    Relator.PRINTMAKER,
    Relator.PROCESS_CONTACT,
    Relator.PRODUCER,
    Relator.PRODUCTION_MANAGER,
    Relator.PRODUCTION_PERSONNEL,
    Relator.PROGRAMMER,
    Relator.PROJECT_DIRECTOR,
    Relator.PROOFREADER,
    Relator.PUBLICATION_PLACE,
    Relator.PUBLISHER,
    Relator.PUBLISHING_DIRECTOR,
    Relator.PUPPETEER,
    Relator.RECIPIENT,
    Relator.RECORDING_ENGINEER,
    Relator.REDACTOR,
    Relator.RENDERER,
    Relator.REPORTER,
    Relator.REPOSITORY,
    Relator.RESEARCH_TEAM_HEAD,
    Relator.RESEARCH_TEAM_MEMBER,
    Relator.RESEARCHER,
    Relator.RESPONDENT,
    Relator.RESPONDENT_APPELLANT,
    Relator.RESPONDENT_APPELLEE,
    Relator.RESPONSIBLE_PARTY,
    Relator.RESTAGER,
    Relator.REVIEWER,
    Relator.RUBRICATOR,
    Relator.SCENARIST,
    Relator.SCIENTIFIC_ADVISOR,
    Relator.SCRIBE,
    Relator.SCULPTOR,
    Relator.SECOND_PARTY,
    Relator.SECRETARY,
    Relator.SET_DESIGNER,
    Relator.SIGNER,
    Relator.SINGER,
    Relator.SOUND_DESIGNER,
    Relator.SPEAKER,
    Relator.SPONSOR,
    Relator.STAGE_MANAGER,
    Relator.STANDARDS_BODY,
    Relator.STEREOTYPER,
    Relator.STORYTELLER,
    Relator.SUPPORTING_HOST,
    Relator.SURVEYOR,
    Relator.TEACHER,
    Relator.TECHNICAL_DIRECTOR,
    Relator.THESIS_ADVISOR,
    Relator.TRANSCRIBER,
    Relator.TRANSLATOR,
    Relator.TYPE_DESIGNER,
    Relator.TYPOGRAPHER,
    Relator.UNIVERSITY_PLACE,
    Relator.VIDEOGRAPHER,
    Relator.VOCALIST,
    Relator.WITNESS,
    Relator.WOOD_ENGRAVER,
    Relator.WOODCUTTER,
    Relator.WRITER_OF_ACCOMPANYING_MATERIAL,
  ];

  static values(): Relator[] {
    return Relator.ALL;
  }

  getCode(): string {
    return this.code;
  }

  getName(): string {
    return this.name;
  }

  toString(): string {
    return this.name;
  }

  static byCode(code: string | null): Relator | null {
    for (const relator of Relator.ALL) {
      if (relator.code.toLowerCase() === (code as string).toLowerCase()) {
        return relator;
      }
    }
    return null;
  }
}
