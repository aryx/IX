(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* mini-pim (docs/plans/done/plan_pim.md): with no command, its window
 * (Pim_window: the suite, Home and its views); with one, from a
 * terminal ("the same store from a terminal, for real use and for the
 * tests"), its mail, of plan_mail.md's stages 2 to 4 and 7, here, and
 * the rest of the store, Pim_store's:
 *
 *     mini-pim send file               the message sent by SMTP
 *     mini-pim list [-n 20] [-q search] [-m mailbox]
 *                                      the newest conversations
 *     mini-pim read uid                a message, marked read
 *     mini-pim reply [-all] uid        the reply to edit, then send
 *     mini-pim forward uid             the forward to edit, then send
 *     mini-pim archive uid...          out of the Inbox, kept
 *     mini-pim snooze uid words        out of it until a day, back then
 *     mini-pim contact uid             its sender made a contact
 *     mini-pim people                  the address book
 *     mini-pim event words             an event (Capture), import file.ics
 *     mini-pim today                   the day: events, tasks, snoozed
 *     mini-pim register, balance       the money (Books), import file.qif
 *     mini-pim remind                  what is due said as its minute comes
 *     mini-pim sync                    Google's calendars (Calendars), the mail
 *     mini-pim budget, assign          the envelopes (Envelopes)
 *
 * By default to Gmail (smtp.gmail.com:465 to send, imap.gmail.com:993
 * to read, TLS from the first byte), as -u, the whole address, with an
 * app password (plan_mail.md: Google's one exception to OAuth), read
 * from the store's file password if the author made one (mode 600,
 * Mail_sync.saved_password), else from the first line of standard
 * input; never written by mini-pim.
 * -s host:port and -plain (no TLS): mini-maild on this machine.
 *
 * send: to whom the message's To:, Cc: and Bcc: say (Smtp.envelope),
 * from its From:; each message's outcome a line. reply and forward
 * print a draft (Mail_compose: Re:, the thread's ids, the text quoted;
 * Fwd:), mutt's way: kept in a file, edited, then sent by send, which
 * sends a file with Attach: (files) or Forward: (the attachments of
 * the message forwarded, from the cache) as a draft, -u its From:. list: a line a
 * conversation (Gmail's X-GM-THRID), the newest first: its newest
 * message's UID, "*" if any of it is unread, the date, who sent it, how
 * many messages, the subject. -q: Gmail's search syntax, done by Gmail
 * (X-GM-RAW). read: the headers to read and the text (Mail_text);
 * archive: Gmail's gesture, the \Inbox label taken off.
 *
 * What list and read fetch is kept in mini-pim's store (Items.mli): a
 * message's item, its headers and labels, written by each list; its
 * bytes in the cache once read. -offline: list and read from the store
 * alone, what the last list and the reads kept, no server. *)

type caps =
  < Cap.network
  ; Cap.open_in
  ; Cap.open_out
  ; Cap.readdir
  ; Cap.env
  ; Cap.stdin
  ; Cap.stdout
  ; Cap.stderr
  ; Cap.fork
  ; Cap.exec
  ; Cap.wait
  ; Cap.clock >

let usage =
  "usage: mini-pim [-s host:port] [-plain] [-u user] command\n\
  \  send file                         a message sent\n\
  \  list [-n 20] [-q search] [-m mailbox]\n\
  \                                    the newest conversations\n\
  \  read uid                          a message, marked read\n\
  \  fetch [-m mailbox]                the texts of what list kept, for offline\n\
  \  reply [-all] uid, forward uid     a draft to edit, then send\n\
  \  archive uid...                    out of the Inbox\n\
  \  star uid..., unstar uid...        Gmail's star; -m '[Gmail]/Starred' list\n\
  \  snooze uid words                  out of it until a day: monday, in 3 days\n\
  \  search query                      the store's items: from:alice is:task\n\
  \                                    label:travel before:2026-12-01 -word\n\
  \  show id                           an item, its links both ways\n\
  \  contact uid, people               the sender a contact; the address book\n\
  \  add id [name=value...]            an item (task:pay-rent due=2026-11-05)\n\
  \  set id name=value...              its fields (name= takes one away)\n\
  \  remove id...                      items gone from the store\n\
  \  event words                       an event: lunch with alice tue 12:30\n\
  \  import file.ics, import file.qif  an iCalendar file's events; a bank's\n\
  \                                    lines, those not there yet (-a account)\n\
  \  register [-a account], balance    the money: a register; every account\n\
  \  today                             the day's events, tasks late and due\n\
  \  sync                              the calendars of ~/.ix-pim/calendars\n\
  \                                    fetched; with -u the Inbox too\n\
  \  import file.vcf                   contacts (Google Contacts' export)\n\
  \  budget, assign Groceries 400      the envelopes; money to one\n\
  \  remind [-every 5]                 each reminder as its minute comes, and\n\
  \                                    with -u new mail from people\n\
  \  -s      the server (smtp.gmail.com:465 to send, imap.gmail.com:993 else)\n\
  \  -plain  no TLS (mini-maild, on this machine)\n\
  \  -offline  list and read what the store has, no server\n\
  \  -v, -debug  what it reads, writes and fetches, on standard error\n\
  \  -u      the account: log in as that user, the password the store's\n\
  \          file (~/.ix-pim/password, mode 600) or the first line of stdin;\n\
  \          without -u, the store's file user (~/.ix-pim/user)\n\
  with no command, the window: mini-pim user=... [server=host:port]\n\
  \                             [smtp=host:port] [plain]"

type options = {
  server : (string * int) option;
  plain : bool;
  user : string option;
  count : int;
  query : string option;
  mailbox : string;
  offline : bool;
  all : bool; (* reply to all *)
  today : Civil.date; (* -today, for the tests: else the clock's *)
  account : string; (* -a, the money's: Assets:Checking *)
  at : int option; (* -at 12:20, remind's one minute, for the tests *)
  every : int; (* -every, remind's minutes between two looks at the mail *)
  args : string list; (* the command and its arguments *)
}

let rec options (o : options) (args : string list) : options option =
  match args with
  | [] -> if o.args = [] then None else Some { o with args = List.rev o.args }
  | "-s" :: hp :: rest -> (
      match String.rindex_opt hp ':' with
      | Some i -> (
          let port = String.sub hp (i + 1) (String.length hp - i - 1) in
          match int_of_string_opt port with
          | Some port ->
              options { o with server = Some (String.sub hp 0 i, port) } rest
          | None -> None)
      | None -> None)
  | "-plain" :: rest -> options { o with plain = true } rest
  (* (every ix program's: docs/man/1/common.md) *)
  | "-v" :: rest -> Logs.set_level (Some Logs.Info); options o rest
  | "-debug" :: rest -> Logs.set_level (Some Logs.Debug); options o rest
  | "-quiet" :: rest -> Logs.set_level None; options o rest
  | "-u" :: u :: rest -> options { o with user = Some u } rest
  | "-n" :: n :: rest -> (
      match int_of_string_opt n with
      | Some n -> options { o with count = n } rest
      | None -> None)
  | "-q" :: q :: rest -> options { o with query = Some q } rest
  | "-m" :: m :: rest -> options { o with mailbox = m } rest
  | "-offline" :: rest -> options { o with offline = true } rest
  | "-all" :: rest -> options { o with all = true } rest
  | "-a" :: a :: rest -> options { o with account = a } rest
  | "-at" :: t :: rest -> (
      match Events.minutes t with
      | Some m -> options { o with at = Some m } rest
      | None -> None)
  | "-every" :: n :: rest -> (
      match int_of_string_opt n with
      | Some n when n > 0 -> options { o with every = n } rest
      | _ -> None)
  | "-today" :: d :: rest -> (
      match Search.date d with
      | Some today -> options { o with today } rest
      | None -> None)
  (* (a search's words as they are: -is:message is a word, no flag; an
   * assignment's, -50 an amount) *)
  | "search" :: (_ :: _ as words) when o.args = [] ->
      Some { o with args = "search" :: words }
  | "assign" :: (_ :: _ as words) when o.args = [] ->
      Some { o with args = "assign" :: words }
  | flag :: _ when String.length flag > 1 && flag.[0] = '-' -> None
  | a :: rest -> options { o with args = a :: o.args } rest

let fail = Pim_store.fail

(* the store's password file (Mail_sync.saved_password), else the first
 * line of standard input *)
let password (caps : < Cap.env ; Cap.open_in ; Cap.stdin ; .. >) :
    (string, string) result =
  match Mail_sync.saved_password caps with
  | Error e -> Error e
  | Ok (Some p) -> Ok p
  | Ok None -> (
      match In_channel.input_line (Console.stdin caps) with
      | Some p -> Ok (String.trim p)
      | None -> Error "no password: ~/.ix-pim/password, or standard input")

(*****************************************************************************)
(* Sending *)
(*****************************************************************************)

let server (o : options) (default : Mail_sync.server) : Mail_sync.server =
  match o.server with
  | Some (host, port) -> { Mail_sync.host; port; plain = o.plain }
  | None -> { default with plain = o.plain }

(* a message as written; or a draft (reply, forward: what has attach:
 * or forward:), made the message then *)
let send (caps : < caps ; .. >) (o : options) (file : string) : Exit.t =
  let mail = Mail.parse (FS.read caps (Fpath.v file)) in
  let s = server o Mail_sync.gmail_smtp in
  let draft = Mail.get mail "attach" <> None || Mail.get mail "forward" <> None in
  let auth =
    match o.user with
    | None -> Ok None
    | Some u -> Result.map (fun p -> Some (u, p)) (password caps)
  in
  match (auth, o.user) with
  | Error why, _ -> fail caps why
  | Ok (Some (user, password)), Some _ when draft -> (
      let store = Items.at (Items.place caps) in
      match
        Mail_sync.send_draft caps store s ~user ~password
          (Mail_compose.of_item mail)
      with
      | Ok said -> Console.print caps (said ^ "\n"); Exit.OK
      | Error why -> fail caps why)
  | Ok _, _ when draft -> fail caps "-u: a draft is sent as the user"
  | Ok auth, _ -> (
      (* (a reply's file has no From: yet: the user's) *)
      let mail =
        match (Mail.get mail "from", o.user) with
        | None, Some u -> Mail.set "From" u mail
        | _ -> mail
      in
      match Mail_sync.send caps s ~auth (Mail_compose.complete mail) with
      | Error why -> fail caps why
      | Ok outcomes ->
          List.iter
            (fun o -> Console.print caps (Mail_sync.said o ^ "\n"))
            outcomes;
          if List.for_all (function Smtp.Sent _ -> true | _ -> false) outcomes
          then Exit.OK
          else Exit.Err "refused")

(*****************************************************************************)
(* Reading *)
(*****************************************************************************)

(* the store, and the account (-u): the online commands' and the
 * offline ones'; then [online] in a session or [offline] *)
let reading (caps : < caps ; .. >) (o : options) ~(wake : bool)
    ~(online : Items.t -> string -> Imap.t -> (unit, string) result)
    ~(offline : Items.t -> string -> (unit, string) result) : Exit.t =
  let store = Items.at (Items.place caps) in
  let server = server o Mail_sync.gmail in
  match o.user with
  | None -> fail caps "-u: the user (the account)"
  | Some user -> (
      let r =
        if o.offline then offline store user
        else
          match password caps with
          | Error e -> Error e
          | Ok password -> (
              (* (the snoozed whose day has come back first: Mail_sync) *)
              let woken =
                if wake then
                  Mail_sync.wake caps store server ~user ~password
                    ~today:o.today
                else Ok 0
              in
              match woken with
              | Error e -> Error e
              | Ok _ ->
                  Mail_sync.session caps server ~user ~password
                    ~mailbox:o.mailbox (online store user))
      in
      match r with Ok () -> Exit.OK | Error e -> fail caps e)

(* a line a conversation *)
let show (caps : < Cap.stdout ; .. >) (l : Imap.summary list) : unit =
  List.iter
    (fun (c : Imap.summary list) ->
      let s = List.hd c in
      let many =
        if List.length c > 1 then Printf.sprintf " (%d)" (List.length c) else ""
      in
      Console.print caps
        (Printf.sprintf "%5d %s %-10s %-20s %s\n" s.uid
           (if Conversations.unread c then "*" else " ")
           (Conversations.day s.headers)
           (Conversations.who s.headers ^ many)
           (Conversations.header s.headers "subject")))
    (Conversations.group l)

let list (caps : < caps ; .. >) (o : options) : Exit.t =
  reading caps o ~wake:(o.mailbox = "INBOX")
    ~online:(fun store account t ->
      match
        Mail_sync.list caps store t ~account ~mailbox:o.mailbox ~query:o.query
          o.count
      with
      | Error e -> Error e
      | Ok l -> show caps l; Ok ())
    ~offline:(fun store account ->
      if o.query <> None then Error "-q: a search is the server's"
      else
        let items = Items.all caps store in
        show caps
          (Mail_sync.newest o.count
             (Mail_item.listed items ~account ~mailbox:o.mailbox));
        Ok ())

let print (caps : < Cap.stdout ; .. >) (text : string) : unit =
  let m = Mail.parse text in
  List.iter
    (fun name ->
      let v = Conversations.header m name in
      if v <> "" then
        Console.print caps (String.capitalize_ascii name ^ ": " ^ v ^ "\n"))
    [ "from"; "to"; "cc"; "date"; "subject" ];
  let t = Mail_text.text m in
  Console.print caps
    ("\n" ^ t ^ if String.ends_with ~suffix:"\n" t then "" else "\n")

(* [f] of a message's text and its key in the cache: from the cache
 * when it is there, from the server and into the cache else; marked
 * read on the server and in its item *)
let fetch (caps : < caps ; .. >) (o : options) (uid : int)
    (f : string -> Items.t -> string -> string -> unit) : Exit.t =
  let mailbox = o.mailbox in
  let key store account =
    match Mail_sync.item_of caps store ~account ~mailbox uid with
    | Some item -> Mail_item.key item
    | None -> ""
  in
  reading caps o ~wake:false
    ~online:(fun store account t ->
      match Mail_sync.message caps store t ~account ~mailbox uid with
      | Error e -> Error e
      | Ok text -> f text store account (key store account); Ok ())
    ~offline:(fun store account ->
      match Mail_sync.item_of caps store ~account ~mailbox uid with
      | None -> Error (Printf.sprintf "no message %d in %s here" uid mailbox)
      | Some item -> (
          let key = Mail_item.key item in
          match Items.cached caps store key with
          | Some text -> f text store account key; Ok ()
          | None -> Error (Printf.sprintf "message %d not read yet" uid)))

let read (caps : < caps ; .. >) (o : options) (uid : int) : Exit.t =
  fetch caps o uid (fun text _ _ _ -> print caps text)

(* reply, forward: the draft as a file's text, to edit and send *)
let draft (caps : < caps ; .. >) (o : options) (uid : int) ~(forward : bool) :
    Exit.t =
  fetch caps o uid (fun text _ account key ->
      let m = Mail.parse text in
      let d =
        if forward then Mail_compose.forward ~id:"" ~key m (Mail_text.text m)
        else Mail_compose.reply ~id:"" ~all:o.all ~me:account m (Mail_text.text m)
      in
      let item = Mail_compose.to_item d in
      (* (the item's id: and stamp: are the store's, not the file's) *)
      let fields =
        List.filter
          (fun (f : Mail.field) -> f.name <> "id" && f.name <> "stamp")
          item.fields
      in
      let fields =
        List.map
          (fun (f : Mail.field) ->
            (* in-reply-to is In-Reply-To *)
            let words = String.split_on_char '-' f.name in
            { f with
              name = String.concat "-" (List.map String.capitalize_ascii words) })
          fields
      in
      Console.print caps (Mail.to_string { item with fields }))

(* archive: Gmail's gesture, on the server and in the items *)
let archive (caps : < caps ; .. >) (o : options) (uids : int list) : Exit.t =
  reading caps o ~wake:false
    ~online:(fun store account t ->
      Mail_sync.archive caps store t ~account ~mailbox:o.mailbox uids)
    ~offline:(fun _ _ -> Error "archive: the server's, not -offline")

(* fetch: the texts of the messages listed in the mailbox (-m), those
 * not in the cache yet, to read them offline (Mail_sync.prefetch) *)
let fetch (caps : < caps ; .. >) (o : options) : Exit.t =
  reading caps o ~wake:false
    ~online:(fun store account t ->
      match
        Mail_sync.prefetch caps store t ~account ~mailbox:o.mailbox
          ~said:(fun d n ->
            Console.print caps (Printf.sprintf "%d of %d fetched\n" d n))
      with
      | Ok 0 ->
          Console.print caps "nothing to fetch: all in the store\n";
          Ok ()
      | Ok _ -> Ok ()
      | Error e -> Error e)
    ~offline:(fun _ _ -> Error "fetch: the server's, not -offline")

(* star, unstar: Gmail's star (\Flagged), on the server and the items *)
let star (caps : < caps ; .. >) (o : options) (uids : int list) ~(on : bool) :
    Exit.t =
  reading caps o ~wake:false
    ~online:(fun store account t ->
      Mail_sync.star caps store t ~account ~mailbox:o.mailbox uids ~on)
    ~offline:(fun _ _ -> Error "star: the server's, not -offline")

(* contact: the sender of a message listed made a contact, BBDB's
 * way *)
let contact (caps : < caps ; .. >) (o : options) (uid : int) : Exit.t =
  let store = Items.at (Items.place caps) in
  match o.user with
  | None -> fail caps "-u: the user (the account)"
  | Some account -> (
      match
        Option.bind
          (Mail_sync.item_of caps store ~account ~mailbox:o.mailbox uid)
          People.of_sender
      with
      | None -> fail caps (Printf.sprintf "no sender of %d here" uid)
      | Some c -> (
          match Items.find caps store (Item.id c) with
          | Some _ -> fail caps (Item.id c ^ ": already a contact")
          | None ->
              Items.save caps store c;
              Console.print caps (Item.id c ^ "\n");
              Exit.OK))

(* snooze: the uid's conversation archived until the day the words say,
 * back in the Inbox that day (Mail_sync) *)
let snooze (caps : < caps ; .. >) (o : options) (uid : int) (words : string) :
    Exit.t =
  match When.parse ~today:o.today words with
  | None -> fail caps (words ^ ": not a day (monday, in 3 days, nov 5)")
  | Some until ->
      reading caps o ~wake:false
        ~online:(fun store account t ->
          let listed =
            Mail_item.listed (Items.all caps store) ~account ~mailbox:o.mailbox
          in
          let conversation =
            match
              List.find_opt
                (List.exists (fun (s : Imap.summary) -> s.uid = uid))
                (Conversations.group listed)
            with
            | Some c -> List.map (fun (s : Imap.summary) -> s.uid) c
            | None -> [ uid ]
          in
          match
            Mail_sync.snooze caps store t ~account ~mailbox:o.mailbox
              conversation ~until
          with
          | Error e -> Error e
          | Ok () ->
              Console.print caps ("until " ^ Mail_sync.day until ^ "\n");
              Ok ())
        ~offline:(fun _ _ -> Error "snooze: the server's, not -offline")

(*****************************************************************************)
(* Reminders *)
(*****************************************************************************)

(* a notification too, on Linux: notify-send's, if it is there *)
let notify (caps : < caps ; .. >) (text : string) : unit =
  let path = try CapSys.getenv caps "PATH" with Not_found -> "" in
  if
    List.exists
      (fun d -> d <> "" && Sys.file_exists (Filename.concat d "notify-send"))
      (String.split_on_char ':' path)
  then
    let pid =
      Procs.spawn caps "notify-send" [ "mini-pim"; text ] ~stdin:Unix.stdin
        ~stdout:Unix.stdout
    in
    ignore (Procs.waitpid caps pid)

(* the reminders of the minutes [from, upto) of [day], each a line *)
let say_due (caps : < caps ; .. >) (day : Civil.date) ~(from : int)
    ~(upto : int) ~(bell : bool) : unit =
  let items = Items.all caps (Items.at (Items.place caps)) in
  List.iter
    (fun (m, i) ->
      let text = Remind.say i in
      Console.print caps
        (Printf.sprintf "%s%-6s %s\n" (if bell then "\007" else "")
           (Events.clock (((m mod 1440) + 1440) mod 1440))
           text);
      if bell then notify caps text)
    (Remind.due items day ~from ~upto)

(* the Inbox fetched (the snoozed back first), and the conversations
 * from people not read that were not there before said *)
let new_mail (caps : < caps ; .. >) (o : options) ~(user : string)
    ~(password : string) (today : Civil.date) : unit =
  let store = Items.at (Items.place caps) in
  let server = server o Mail_sync.gmail in
  let from_people () =
    List.filter
      (fun (k, _) -> match k with Today.From _ -> true | _ -> false)
      (Today.lines (Items.all caps store) ~account:user today)
  in
  let before = from_people () in
  let fetched =
    match Mail_sync.wake caps store server ~user ~password ~today with
    | Error e -> Error e
    | Ok _ ->
        Mail_sync.session caps server ~user ~password ~mailbox:"INBOX"
          (fun t ->
            match
              Mail_sync.list caps store t ~account:user ~mailbox:"INBOX"
                ~query:None o.count
            with
            | Error e -> Error e
            | Ok _ -> Ok ())
  in
  match fetched with
  | Error e -> Console.eprint caps ("mail: " ^ e ^ "\n")
  | Ok () ->
      List.iter
        (fun (k, what) ->
          match (k : Today.kind) with
          | From who when not (List.mem (k, what) before) ->
              Console.print caps (Printf.sprintf "\007mail   %s: %s\n" who what);
              notify caps (who ^ ": " ^ what)
          | _ -> ())
        (from_people ())

(* sync: Google's side read (plan_pim.md): each calendar of the store's
 * calendars file fetched (Calendars), then with -u the Inbox, what is
 * new from people said *)
let sync (caps : < caps ; .. >) (o : options) : Exit.t =
  let calendars =
    match Calendars.sources caps with
    | Error e -> Error e
    | Ok l ->
        List.iter
          (fun (s : Calendars.source) ->
            match Calendars.fetch caps s with
            | Ok (saved, removed) ->
                Console.print caps
                  (Printf.sprintf "%-10s %d saved, %d removed\n" s.name saved
                     removed)
            | Error e -> Console.eprint caps (e ^ "\n"))
          l;
        Ok ()
  in
  match (calendars, o.user) with
  | Error e, _ -> fail caps e
  | Ok (), None -> Exit.OK
  | Ok (), Some user -> (
      match password caps with
      | Error e -> fail caps e
      | Ok password ->
          new_mail caps o ~user ~password o.today;
          Exit.OK)

(* remind: plan_pim.md's idea 6, a process of the suite's that says each
 * reminder as its minute comes, the window open or not; every few
 * minutes the calendars fetched, and with -u the mail, what is new
 * from people said. -at: the minute -today, said once, for the
 * tests *)
let remind (caps : < caps ; .. >) (o : options) : Exit.t =
  match o.at with
  | Some m ->
      say_due caps o.today ~from:m ~upto:(m + 1) ~bell:false;
      Exit.OK
  | None -> (
      let password =
        match o.user with
        | None -> Ok None
        | Some _ when o.offline -> Ok None
        | Some _ -> (
            match password caps with Ok p -> Ok (Some p) | Error e -> Error e)
      in
      match password with
      | Error e -> fail caps e
      | Ok password ->
          let zone = Zone.local caps in
          let rec loop (day, minute) (looked : float) =
            let now = CapUnix.gettimeofday caps () in
            let day', minute' = Zone.clock zone now in
            (* the minutes since the last look, a new day's from its
             * first *)
            let from = if day' = day then minute + 1 else 0 in
            say_due caps day' ~from ~upto:(minute' + 1) ~bell:true;
            let looked =
              if now -. looked < float_of_int (o.every * 60) then looked
              else begin
                (* the calendars (Calendars), quietly, then the mail *)
                (match Calendars.sources caps with
                | Ok l ->
                    List.iter
                      (fun s ->
                        match Calendars.fetch caps s with
                        | Ok _ -> ()
                        | Error e -> Console.eprint caps (e ^ "\n"))
                      l
                | Error e -> Console.eprint caps (e ^ "\n"));
                (match (o.user, password) with
                | Some user, Some password ->
                    new_mail caps o ~user ~password day'
                | _ -> ());
                now
              end
            in
            (* (to just after the next minute's start) *)
            CapUnix.sleepf caps (60. -. Float.rem now 60. +. 0.1);
            loop (day', minute') looked
          in
          let now = CapUnix.gettimeofday caps () in
          let day, minute = Zone.clock zone now in
          Console.print caps
            (Printf.sprintf "mini-pim remind: %s %s\n" (Mail_sync.day day)
               (Events.clock minute));
          loop (day, minute - 1) 0.)

let main (caps : < caps ; .. >) (argv : string array) : Exit.t =
  let default =
    {
      server = None;
      plain = false;
      user = None;
      count = 20;
      query = None;
      mailbox = "INBOX";
      offline = false;
      all = false;
      today = When.today caps;
      account = "Assets:Checking";
      at = None;
      every = 5;
      args = [];
    }
  in
  let uids l = List.filter_map int_of_string_opt l in
  let assignments = Pim_store.assignments in
  let parsed = options default (List.tl (Array.to_list argv)) in
  (* (no -u: the store's file user) *)
  let parsed =
    match parsed with
    | Some ({ user = None; _ } as o) -> Some { o with user = Items.user caps }
    | p -> p
  in
  (* (after the options: -v is one) *)
  Logs.info (fun m -> m "store: %s" (Items.place caps));
  match parsed with
  | Some ({ args = [ "send"; file ]; _ } as o) -> send caps o file
  | Some ({ args = [ "list" ]; _ } as o) -> list caps o
  | Some ({ args = [ "read"; uid ]; _ } as o) when uids [ uid ] <> [] ->
      read caps o (int_of_string uid)
  | Some ({ args = [ "reply"; uid ]; _ } as o) when uids [ uid ] <> [] ->
      draft caps o (int_of_string uid) ~forward:false
  | Some ({ args = [ "forward"; uid ]; _ } as o) when uids [ uid ] <> [] ->
      draft caps o (int_of_string uid) ~forward:true
  | Some ({ args = "snooze" :: uid :: (_ :: _ as words); _ } as o)
    when uids [ uid ] <> [] ->
      snooze caps o (int_of_string uid) (String.concat " " words)
  | Some { args = "search" :: (_ :: _ as words); _ } ->
      Pim_store.search caps (String.concat " " words)
  | Some { args = [ "show"; id ]; _ } -> Pim_store.show caps id
  | Some ({ args = [ "contact"; uid ]; _ } as o) when uids [ uid ] <> [] ->
      contact caps o (int_of_string uid)
  | Some { args = [ "people" ]; _ } -> Pim_store.people caps
  | Some ({ args = "event" :: (_ :: _ as words); _ } as o) ->
      Pim_store.event caps o.today (String.concat " " words)
  | Some ({ args = [ "import"; file ]; _ } as o) ->
      Pim_store.import caps o.account file
  | Some ({ args = [ "register" ]; _ } as o) ->
      Pim_store.register caps o.account
  | Some { args = [ "balance" ]; _ } -> Pim_store.balance caps
  | Some ({ args = [ "remind" ]; _ } as o) -> remind caps o
  | Some ({ args = [ "sync" ]; _ } as o) -> sync caps o
  | Some { args = [ "budget" ]; _ } -> Pim_store.budget caps
  | Some ({ args = [ "fetch" ]; _ } as o) -> fetch caps o
  | Some ({ args = "assign" :: (_ :: _ :: _ as words); _ } as o) ->
      Pim_store.assign caps o.today words
  | Some ({ args = [ "today" ]; _ } as o) ->
      let account = match o.user with Some u -> u | None -> "" in
      Pim_store.today caps ~account o.today
  | Some ({ args = "add" :: id :: l; _ } as o) when assignments l <> None -> (
      match Pim_store.days o.today (Option.get (assignments l)) with
      | Ok fields -> Pim_store.add caps id fields
      | Error e -> fail caps e)
  | Some ({ args = "set" :: id :: (_ :: _ as l); _ } as o)
    when assignments l <> None -> (
      match Pim_store.days o.today (Option.get (assignments l)) with
      | Ok fields -> Pim_store.set caps id fields
      | Error e -> fail caps e)
  | Some { args = "remove" :: (_ :: _ as ids); _ } -> Pim_store.remove caps ids
  | Some ({ args = "archive" :: (_ :: _ as l); _ } as o)
    when List.length (uids l) = List.length l ->
      archive caps o (uids l)
  | Some ({ args = ("star" | "unstar") :: (_ :: _ as l); _ } as o)
    when List.length (uids l) = List.length l ->
      star caps o (uids l) ~on:(List.hd o.args = "star")
  | _ ->
      Console.eprint caps (usage ^ "\n");
      Exit.Err "usage"

(* the window (Pim_window, the suite), its screen the window's; the
 * platform's words on the command line, and the window's flags *)
let window (caps : < caps ; Cap.argv ; .. >) : Exit.t =
  let flags = ("window", "") :: Playground_platform.flags caps in
  (* (no user=: the store's file user) *)
  let flags =
    match (List.assoc_opt "user" flags, Items.user caps) with
    | None, Some u -> ("user", u) :: flags
    | _ -> flags
  in
  Logs.info (fun m -> m "store: %s" (Items.place caps));
  let wcaps = (caps :> Pim_window.caps) in
  Playground_platform.run_app caps flags
    (Playground.game Pim_window.view (Pim_window.update wcaps)
       (Pim_window.initial wcaps flags));
  Exit.OK

let commands =
  [ "send"; "list"; "read"; "reply"; "forward"; "archive"; "snooze"; "search";
    "show"; "add"; "set"; "contact"; "people"; "event"; "import"; "today";
    "register"; "balance"; "remind"; "sync"; "budget"; "assign"; "star";
    "unstar"; "fetch"; "remove" ]

let () =
  Cap.main (fun caps ->
      Exit.exit caps
        (Exit.catch (fun () ->
             let argv = CapSys.argv caps in
             (* the traces' reporter, before the flags: -v, -debug *)
             Logging.setup caps ~name:"mini-pim";
             (* a command: the command line; else the window *)
             if List.exists (fun a -> List.mem a commands) (Array.to_list argv)
             then main caps argv
             else window caps)))
