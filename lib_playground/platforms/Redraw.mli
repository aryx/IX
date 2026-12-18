(* A view drawn again only where it changed
 * (docs/plans/done/plan_playground.md, decision 8): the pixels a frame
 * costs are the ones that differ from the frame before, not all of the
 * window's.
 *
 * A view is a list of shapes. The shapes of the last frame that are not
 * in this one, and those of this one that were not in the last, are
 * what changed: the boxes around them (in pixels) are drawn again, all
 * the shapes in each, and nothing else is touched. Tetris's falling
 * piece is four squares of some 230,000 pixels.
 *
 * When it is off ([enabled] is false, the simple way), each frame is
 * the whole picture. The pixels are the same either way.
 *
 * Two groups at the same place are compared the same way, by their
 * members: lighting a link of a page drawn as one group redraws the
 * link's box, not the page's.
 *
 * It does not see two shapes that stay as they are but change places
 * in the list, one over the other (which one is on top changes, but no
 * shape does).
 *
 * It is possible at all because a view is data (Playground.mli): two
 * frames are two lists, and what changed is found by comparing
 * values, before a pixel is made. A program that drew by calling
 * the screen would have to say itself what it dirtied.
 *
 * terminology:
 * The boxes are what games call *dirty rectangles* and what window
 * systems call *damage*: the part of the screen that is no longer right.
 * A window system does the same accounting from the other side --
 * it tells a program which part of its window was uncovered and
 * must be drawn again (X's Expose event; Plan 9's rio keeps the
 * window's pixels itself and asks for nothing).
 *
 * reframe:
 * Comparing the new list with the old and touching only the
 * difference is what React does to a page, there called the virtual
 * DOM's diff: the view is a function that gives the whole picture
 * each time, and the saving is made below it, where the program
 * does not see it. *)

val enabled : bool ref

(* false: the shapes are compared at the top of the list only, and a
 * group as a whole (the old way); true: they are compared inside the
 * groups too, and two groups at the same place by their members *)
val groups : bool ref

(* a platform's redraw= flag: "all" draws each frame whole, "top"
 * compares the shapes at the top only, and "nomove" moves no pixels
 * ([moved] always None) *)
val choose : string option -> unit

type t

(* a picture of width by height pixels, [scale] pixels a unit of the
 * playground's, on white *)
val create : width:int -> height:int -> scale:float -> Shape_render_software.options -> t

(* [frame t shapes]: the parts of the picture that are not what they
 * were at the last frame, each as its box (x0, y0, x1, y1, where x1
 * and y1 are not in it) and its pixels, a Framebuffer of the box's
 * size. The first frame is the whole picture; a frame like the one
 * before gives no part. *)
val frame : t -> Playground.shape list -> ((int * int * int * int) * Framebuffer.t) list

(* [changed t bounds shapes]: the same accounting without the pixels,
 * for a platform that draws them itself (the draw device). It returns
 * the boxes that changed since the last frame, where a shape's box is
 * given by [bounds] (the pixels it may paint, on that platform). None
 * means all of the picture (the first frame, or a frame where most of
 * it changed), and Some [] means nothing. *)
val changed : t -> (Playground.shape -> (int * int * int * int) option) -> Playground.shape list -> (int * int * int * int) list option

(* [moved t bounds shapes], when [changed] said None (all of the
 * picture) for these shapes: is this frame the one before with one
 * group moved up or down, a page scrolled? Some (band, dy, boxes): the
 * band's pixels go dy rows down (up when dy < 0), then the boxes are
 * drawn again as [changed]'s are, which is the picture this frame
 * makes. None: all of the picture, as [changed] said.
 * The group is a pair of groups in the two frames that differ by
 * their y alone, its members compared; the shapes under the band are
 * none or a rectangle that covers it (a page's background), so its
 * pixels moved are right; what is over it, what changed elsewhere and
 * the band's side uncovered are among the boxes. For a platform that
 * keeps its picture and can copy a part of it to another place (the
 * draw device's draw of an image on itself).
 * reframe: a window system's scroll (Plan 9's frame library, X's
 * XCopyArea): the lines still seen are moved, the new ones drawn. *)
val moved : t -> (Playground.shape -> (int * int * int * int) option) -> Playground.shape list -> ((int * int * int * int) * int * (int * int * int * int) list) option

(* copies the parts where they go in a picture of the whole (for a
 * platform that keeps one, to write the frame to a file) *)
val paste : Framebuffer.t -> ((int * int * int * int) * Framebuffer.t) list -> unit
