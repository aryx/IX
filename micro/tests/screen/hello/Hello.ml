(* The screen's first program (tests/screen.sh): a page with a title,
 * the lines typed drawn under it and said on the console, a mark where
 * the mouse clicks. It calls Cap.boot() itself, as a test may. *)

let caps : Cap.t = Cap.boot ()
let font : Font.t = Font.load caps.read "micro/fonts/plan9.hex"

let b : Graphics.bitmap =
  Graphics.create (Screen.width caps.screen) (Screen.height caps.screen)

let paper : int = Graphics.paper
let ink : int = Graphics.black
let red : int = Graphics.rgb 200 0 0  (* the mark of a click *)

let line_rect (y : int) : Graphics.rect =
  { left = 8; top = y; right = b.width - 8; bottom = y + Font.height }

(* The line typed so far at y, with its caret. *)
let show_line (line : string) (y : int) : unit =
  let r = line_rect y in
  Graphics.draw b r (Color paper) (Box r);
  Graphics.draw b r (Color ink) (Text (font, (8, y), line));
  let x = 8 + Graphics.text_width line in
  Graphics.draw b r Invert
    (Box { left = x; top = y; right = x + 2; bottom = y + Font.height });
  Screen.show caps.screen b.pixels

let rec loop (line : string) (y : int) : unit =
  match Input.wait caps.input 0 with
  | Input.Key '\n' ->
      print_endline line;
      let r = line_rect y in
      Graphics.draw b r (Color paper) (Box r);
      Graphics.draw b r (Color ink) (Text (font, (8, y), line));
      show_line "" (y + Font.height);
      loop "" (y + Font.height)
  | Input.Key c ->
      let line = line ^ String.make 1 c in
      show_line line y;
      loop line y
  | Input.Mouse (x, my, _) ->
      let r : Graphics.rect =
        { left = x - 4; top = my - 4; right = x + 4; bottom = my + 4 }
      in
      Graphics.draw b (Graphics.whole b) (Color red) (Box r);
      Screen.show caps.screen b.pixels;
      loop line y
  | Input.Release _ | Input.Timeout -> loop line y
  | Input.End -> ()

let () =
  let all = Graphics.whole b in
  Graphics.draw b all (Color paper) (Box all);
  let title : Graphics.rect =
    { left = 0; top = 0; right = b.width; bottom = Font.height + 4 }
  in
  Graphics.draw b all (Color Graphics.pale_blue) (Box title);
  Graphics.draw b all (Color ink) (Frame title);
  Graphics.draw b all (Color ink) (Text (font, (8, 2), "u-IX: type, click"));
  show_line "" 32;
  loop "" 32
