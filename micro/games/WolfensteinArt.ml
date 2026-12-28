(* Claude Code
 * Copyright (C) 2026 Yoann Padioleau. LGPL 2.1: see license.txt.
 *
 * The pictures of Wolfenstein, each written as rows of letters. Id
 * Software's are its own: these are drawn for u-IX.
 *)

(*****************************************************************************)
(* What stands in the maze, and the gun *)
(*****************************************************************************)

let gold : int = Graphics.rgb 255 192 0

(* The colours of the pictures below, none where one sees through. *)
let palette (c : char) : int option =
  match c with
  | '#' -> Some gold
  | 'y' -> Some Graphics.yellow
  | 'h' -> Some (Graphics.rgb 64 32 0)
  | 's' -> Some (Graphics.rgb 255 192 160)
  | 'u' -> Some (Graphics.rgb 128 64 32)
  | 'r' -> Some Graphics.dark_red
  | 'g' -> Some Graphics.grey
  | 'k' | 'm' -> Some Graphics.black
  | _ -> None

(* The picture of a treasure. In a picture, 16 points are as long as the
 * side of a cell: the cup is half as high as a wall. *)
let cup : string array =
  [
    "########";
    "#.yyyy.#";
    "#.yyyy.#";
    ".#yyyy#.";
    "...yy...";
    "...##...";
    "..####..";
    ".######.";
  ] |> Array.of_list

let guard : string array =
  [
    "................";
    "......hhhh......";
    ".....hhhhhh.....";
    "......ssss......";
    "......ssss......";
    "....uuuuuuuu....";
    "...uuuuuuuuuu...";
    "...uuukmmkuuu...";
    "....sskkkkss....";
    ".....kkkkkk.....";
    ".....uuuuuu.....";
    ".....uu..uu.....";
    ".....uu..uu.....";
    ".....uu..uu.....";
    ".....kk..kk.....";
    "....kkk..kkk....";
  ] |> Array.of_list

let body : string array =
  [
    "......uuuu......";
    ".hssuuuuuuuukkk.";
    "hhssuuuuuuuuukk.";
    "..rrrrrrrrrr....";
  ] |> Array.of_list

let gun : string array =
  [
    "....ffff....";
    "...ffffff...";
    ".....mm.....";
    "....gkkg....";
    "....gkkg....";
    "....gkkg....";
    "...ssggss...";
    "..sssggsss..";
    "..ssssssss..";
  ] |> Array.of_list

(* The picture of a gun that shoots: the fire is at the points f, which
 * are else seen through, and at the gun's mouth m. *)
let firing (picture : string array) : string array =
  Array.init (Array.length picture) (fun (row : int) ->
      picture.(row)
      |> String.map (fun (c : char) -> if c = 'f' || c = 'm' then 'y' else c))

(*****************************************************************************)
(* The walls *)
(*****************************************************************************)

(* The pictures on the walls, 16 by 16 for the side of a cell. A digit is
 * the light of a point, in quarters of the wall's own colour: so one
 * picture serves for walls of several colours. *)
let bricks : string array =
  [
    "4444444244444442";
    "4333333243333332";
    "4333333243333332";
    "2222222222222222";
    "4442444444424444";
    "3332433333324333";
    "3332433333324333";
    "2222222222222222";
    "4444444244444442";
    "4333333243333332";
    "4333333243333332";
    "2222222222222222";
    "4442444444424444";
    "3332433333324333";
    "3332433333324333";
    "2222222222222222";
  ] |> Array.of_list

let stones : string array =
  [
    "4444444444244444";
    "4333333333243333";
    "4333333433243333";
    "4334333333243343";
    "4333333333243333";
    "4333333333243333";
    "3333333333233333";
    "2222222222222222";
    "4444244444444444";
    "3333243333333333";
    "3333243334333333";
    "3433243333333433";
    "3333243333333333";
    "3333243333333333";
    "3333233333333333";
    "2222222222222222";
  ] |> Array.of_list
