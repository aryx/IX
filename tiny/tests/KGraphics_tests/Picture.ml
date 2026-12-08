(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt. *)

(* KGraphics.ml's test: a picture on the screen, all of it drawn by
 * messages, and what the bad ones are answered. In tiny-ml's ML and
 * OCaml's: KGraphics_test.sh runs it on the host (Host.ml) and on
 * tiny-machine (machine.ml), for the same screen and the same lines. *)

open KGraphics

(* the messages are TinyLibDraw's; here, an image at any rectangle *)
module D = TinyLibDraw

let colour = D.d_colour
let image id x0 y0 x1 y1 v = D.msg 'a' [ id; x0; y0; x1; y1; 0; v ]
(* (the messages' numbers flat, as the kernel reads them) *)
let draw_ dst src mask x0 y0 x1 y1 px py =
  D.d_draw dst src mask (x0, y0, x1, y1) (px, py)
let fill dst src x0 y0 x1 y1 = D.d_fill dst src (x0, y0, x1, y1)
let line_ dst src xa ya xb yb = D.d_line dst src (xa, ya) (xb, yb)
let text_ dst src x y s = D.d_text dst src (x, y) s

(* the font's size bytes are at [bits]; the screen at its address, the
 * images' memory after it, to the last page *)
let picture (caps : < Kcap.screen; .. >) bits size =
  arena 0xfc0000 0x3f000;
  let screen = { r = rect 0 0 1024 768; at = 0xf00000; repl = false } in
  let c = connect screen (font_mask caps bits size (alloc 16384)) in
  let send s = messages caps c s in
  let grey = 1 and blue = 2 and white = 3 and black = 4 and red = 5
  and yellow = 6 and green = 7 in
  send (colour grey 0xaa ^ colour blue 0x36 ^ colour white 255 ^
        colour black 0 ^ colour red 0xf0 ^ colour yellow 0xfc ^
        colour green 0x3f);
  (* rectangles: whole, off the screen's corners, of no pixel *)
  send (fill 0 grey 0 0 1024 768 ^ fill 0 blue 40 40 200 120 ^
        fill 0 red (-30) (-20) 60 30 ^ fill 0 yellow 984 728 1084 788 ^
        fill 0 red 300 300 290 310);
  (* texts: whole, cut by the screen's right side and its top, a byte that
   * is no character *)
  send (text_ 0 white 48 48 "KGraphics" ^
        text_ 0 black 48 72 "one operation: draw" ^
        text_ 0 black 924 200 "cut by the side" ^
        text_ 0 yellow 300 (-8) "cut by the top" ^
        text_ 0 red 48 96 "caf\233!");
  (* lines from the middle: each way, to the corners, off the screen, a
   * point *)
  List.iter (fun (x, y) -> send (line_ 0 black 320 240 x y))
    [ 20, 140; 120, 470; 1023, 767; 1084, 300; 320, 130 ];
  List.iter (fun (x, y) -> send (line_ 0 black 320 240 x y))
    [ 520, 240; 0, 0; 400, 200; 330, 470; 320, 240 ];
  (* an image off the screen (a window): drawn in, then on the screen,
   * whole, cut, and from a point of it *)
  send (image 10 0 0 120 60 0x3f ^ line_ 10 black 0 0 119 0 ^
        line_ 10 black 119 0 119 59 ^ line_ 10 black 119 59 0 59 ^
        line_ 10 black 0 59 0 0 ^ text_ 10 black 8 8 "a window" ^
        fill 10 blue 20 34 100 50 ^ text_ 10 white 24 34 "of ML" ^
        draw_ 0 10 (-1) 240 20 360 80 0 0 ^
        draw_ 0 10 (-1) 964 20 1084 80 0 0 ^
        draw_ 0 10 (-1) 400 300 600 400 30 10);
  (* an image whose corner is not the origin *)
  send (image 11 100 100 140 130 0xfc ^ line_ 11 red 100 100 139 129 ^
        draw_ 0 11 (-1) 400 40 440 70 100 100);
  (* a pattern: two pixels by two, repeating; as a source, from two
   * points, and as a mask *)
  send (D.msg 'a' [ 12; 0; 0; 2; 2; 1; 255 ] ^ fill 12 black 0 0 1 1 ^
        fill 12 black 1 1 2 2 ^ fill 0 12 40 300 140 380 ^
        draw_ 0 12 (-1) 150 300 250 380 1 0 ^
        draw_ 0 red 12 40 390 140 440 0 0);
  (* an image through a mask that is no pattern: a hole of 60 by 30 *)
  send (image 13 0 0 120 60 0 ^ fill 13 white 30 15 90 45 ^
        draw_ 0 10 13 150 390 270 450 0 0);
  (* an image drawn on itself, each way (a text scrolled), shown after each *)
  send (draw_ 10 10 (-1) 0 0 120 55 0 5 ^ draw_ 0 10 (-1) 500 100 620 160 0 0 ^
        draw_ 10 10 (-1) 0 7 120 60 0 0 ^ draw_ 0 10 (-1) 500 170 620 230 0 0 ^
        draw_ 10 10 (-1) 9 0 120 60 0 0 ^ draw_ 0 10 (-1) 500 240 620 300 0 0 ^
        draw_ 10 10 (-1) 0 0 109 60 11 0 ^ draw_ 0 10 (-1) 500 310 620 370 0 0);
  (* rows of pixels: a ramp of the 256 colours sixteen times, whole; cut
   * by the left side; by the right; off the bottom *)
  let ramp =
    let rec go i acc =
      if i < 0 then acc else go (i - 1) (String.make 1 (Char.chr i) ^ acc)
    in
    go 255 ""
  in
  for y = 0 to 15 do
    send (D.msg 'p' [ 0; 40; 452 + y; 256 ] ^ ramp ^
          D.msg 'p' [ 0; -200; 130 + y; 256 ] ^ ramp ^
          D.msg 'p' [ 0; 984; 130 + y; 256 ] ^ ramp)
  done;
  send (D.msg 'p' [ 0; 0; 768; 256 ] ^ ramp ^ D.msg 'p' [ 0; 0; -1; 256 ] ^ ramp);
  (* ellipses: circles of radius 0 to 10, outlines then filled; wide
   * and tall ones; cut by each side of the screen; a huge one whose
   * top only is on the screen *)
  let ellipse_ dst src cx cy a b = D.d_ellipse dst src (cx, cy) a b in
  let fill_ellipse_ dst src cx cy a b = D.d_fill_ellipse dst src (cx, cy) a b in
  for r = 0 to 10 do
    send (ellipse_ 0 black (40 + (30 * r)) 510 r r ^
          fill_ellipse_ 0 blue (40 + (30 * r)) 540 r r)
  done;
  send (ellipse_ 0 black 450 520 100 30 ^ fill_ellipse_ 0 red 450 520 60 12 ^
        ellipse_ 0 white 620 560 20 70 ^ fill_ellipse_ 0 green 100 620 80 1 ^
        ellipse_ 0 black 100 650 0 20);
  send (fill_ellipse_ 0 yellow (-20) 620 60 30 ^
        fill_ellipse_ 0 red 1030 420 40 40 ^
        ellipse_ 0 black 700 0 50 30 ^ ellipse_ 0 white 300 760 80 40);
  send (ellipse_ 0 black 512 16000 16383 15300);
  (* polygons: a triangle; a star in one stroke, its middle a hole; a
   * rectangle's corners over that rectangle in red (no red left); one
   * cut by the screen's right side and one by its bottom; two as
   * large as a polygon may be, a slanted band four pixels wide and a
   * tall one, of which the screen has a small part *)
  send (D.d_fill_polygon 0 red [ 700, 500; 760, 600; 660, 580 ] ^
        D.d_fill_polygon 0 blue
          [ 830, 500; 866, 610; 772, 542; 888, 542; 794, 610 ]);
  send (fill 0 red 700 630 760 660 ^
        D.d_fill_polygon 0 white [ 700, 630; 760, 630; 760, 660; 700, 660 ]);
  send (D.d_fill_polygon 0 green [ 980, 600; 1100, 640; 980, 680 ] ^
        D.d_fill_polygon 0 yellow [ 850, 700; 900, 800; 800, 800 ]);
  send (D.d_fill_polygon 0 black
          [ -8000, -7440; -7996, -7440; 8380, 8936; 8376, 8936 ] ^
        D.d_fill_polygon 0 white [ 970, 480; 990, 480; 990, 16000; 970, -300 ]);
  (* an image freed, its memory another's *)
  send (D.msg 'f' [ 10 ] ^ image 14 0 0 60 120 0xf0 ^
        text_ 14 white 6 50 "again" ^ draw_ 0 14 (-1) 570 350 630 470 0 0);
  (* the bad messages, each said; the others in its write are done
   * (the lists are short and a write is messages joined: tiny-ml has
   * 11 registers for an expression, and a list's elements are one) *)
  let bad s =
    try send s; print_string "taken\n"
    with Graphics why -> print_string (why ^ "\n")
  in
  bad "z";
  bad (fill 0 white 0 470 10 480 ^ "d\001");
  bad (fill 0 9 0 0 10 10);
  bad (draw_ 0 white 9 0 0 10 10 0 0);
  bad (D.msg 'f' [ 0 ]);
  bad (D.msg 'f' [ 10 ]);
  bad (colour 14 0);
  bad (colour 0 0);
  bad (image 15 0 0 0 10 0);
  bad (image 15 0 0 3000 10 0);
  bad (image 15 0 0 1024 1024 0);
  (* an image with no room, a draw of it, skipped; the fill after done *)
  bad (image 15 0 0 1024 1024 0 ^ draw_ 0 15 (-1) 0 0 10 10 0 0 ^
       fill 0 green 20 470 30 480);
  bad (text_ 0 white 0 0 "cut" ^ "\005");
  bad (D.msg 's' [ 0; white; 0; 0; 9 ] ^ "short");
  bad (D.msg 'p' [ 0; 0; 0; 9 ] ^ "short");
  bad (D.msg 'p' [ 9; 0; 0; 1 ] ^ "x");
  bad (D.msg 'e' [ 0; white; 10; 10; -1; 5 ]);
  bad (D.msg 'E' [ 0; white; 10; 10; 5; 16384 ]);
  bad (D.msg 'E' [ 0; white; 10; 10; 5 ]);
  bad (D.d_fill_polygon 0 white [ 0, 0; 16384, 10; 0, 10 ]);
  bad (D.msg 'P' [ 0; white; -1 ]);
  bad (D.msg 'P' [ 0; white; 3; 0; 0; 10; 0 ]);
  bad (D.d_fill_polygon 0 9 [ 0, 0; 10, 0; 0, 10 ]);
  bad (fill 0 green 10 470 20 480);
  (* the connection's end: the memory one block again, but the font *)
  disconnect c;
  List.iter (fun (a, n) ->
      print_string ("free: " ^ string_of_int n ^ " bytes at "
                    ^ string_of_int (a - 0xfc0000) ^ "\n"))
    !blocks

