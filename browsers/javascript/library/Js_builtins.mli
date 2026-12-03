(* Js_builtins is what a script finds already there (console, Math,
   String, Number, parseInt, JSON, Object.keys), and the methods of
   strings and arrays.

   (See mini-chrome's notes_javascript.md, section 8.) They are host
   functions (Js_value's Host_function): OCaml functions that the
   engine calls like the script's own. A method call on a string or an
   array ("abc".toUpperCase(), xs.map(f)) finds its method in its
   kind's **prototype** object, [protos] (String.prototype,
   Array.prototype), at the end of the chain that Js_eval walks. A
   script can read them, call them on other things, and add its own
   (stage C8 of mini-chrome's first plan; class, the exercise left
   then, has been in Js_eval since).

     "abc".toUpperCase()      "abc" is not an object, so its methods are
                              looked for in protos.strings, where
                              toUpperCase is a Host_function, called
                              with this = "abc"
     String.prototype.shout = function () { return this + "!" }
     "abc".shout()            the same object, with one more property:
                              "abc!"

   cs-history:
   What is there tells who was copied, and when. Math and Date come
   from Java's of 1995, taken in the ten days. Date came with
   java.util.Date's mistakes, months counted from 0 and getYear's
   years since 1900, which Java deprecated in 1997 and JavaScript
   cannot. The strings' methods come from Perl and Java. The arrays'
   forEach, map and filter come from functional languages, and came
   late: in Firefox 1.5 (2005) as "array extras", and in the standard
   in ES5 (2009). Before them, every library shipped its own each
   (Underscore is that library).
   And how thin the standard library stayed was shown in March 2016,
   when one author withdrew his eleven-line left-pad from the npm
   registry and thousands of builds failed: padStart was added to the
   language the next year.

     console      log (its arguments shown, joined by spaces), error, warn
     Math         floor ceil round trunc abs sign sqrt pow min max random PI
     String, Number, Boolean, parseInt, parseFloat, isNaN
     JSON         stringify
     Object.keys, create, getPrototypeOf, assign; Array.isArray, from
     RegExp, Date (Date.now, its getters), Error and its kinds
     encodeURIComponent, decodeURIComponent, encodeURI, String.fromCharCode
     strings      toUpperCase toLowerCase slice substring charAt indexOf includes
                  startsWith endsWith split trim repeat padStart concat
                  lastIndexOf charCodeAt substr match replace search (with
                  a regular expression or a string), split by one
     arrays       push pop shift unshift join indexOf includes slice concat
                  reverse sort forEach map filter reduce find findIndex some every
                  splice lastIndexOf

   Math.random is **seeded** (with Lehmer's generator, the
   Playground's: Lehmer.mli), so that a page of mini-netscape draws
   the same numbers at each run and a golden frame stays golden.
   mini-node's first Math.random() is the same number at every run.

   A function given to map, forEach, sort ... is called back through
   [call], the interpreter's (Js_eval), which is passed in rather than
   named, so that this module needs nothing of the interpreter.

   Where it stands: three layers make what a script finds. The first
   is this one, in OCaml, for what ES5 had and what needs the engine's
   insides. The second is Js_globals, in OCaml, for what libraries
   test for (Symbol, Map, Reflect). The third is Js_prelude, in
   JavaScript, for what ES2016 and later editions added and can be
   written over the first two. Js_eval.create_with installs the three
   in that order. What belongs to the browser and not to the language
   (document, window, setTimeout, fetch) is a host's, Browser_script's,
   and mini-node has none of it.

   worse-is-better:
   sort with no function compares its items as strings: [10, 9, 1]
   sorted is [1, 10, 9], here as everywhere. An array may hold
   anything, and the one order that anything has is the order of its
   text. The rule is simple to state and to implement, and wrong for
   the most common case. Pages count on it, so it stays, and every programmer
   learns to write sort((a, b) => a - b).

   Reference: ECMA-262 5.1, section 15 (the standard built-in
   objects: 15.4 Array, 15.5 String, 15.8 Math, 15.9 Date); Allen
   Wirfs-Brock and Brendan Eich, "JavaScript: The First 20 Years" (HOPL
   IV, 2020), for where each came from. *)
(* ix: copied from languages/javascript/library/Js_builtins.mli in the
 * author's mini-chrome, at its commit 8af888e (docs/plans/plan_browser.md) *)

(* the prototypes: the objects in which a property that is not an
 * object's own is looked for next. There is a string's, an array's, a
 * plain object's (Object.prototype: hasOwnProperty, toString), a
 * function's (Function.prototype: call, apply, bind), a regular
 * expression's (exec, test), and a number's (toFixed). Each is also
 * its constructor's prototype property (String.prototype,
 * Array.prototype...), where a script finds them, calls them on other
 * things (hn.js's Array.prototype.indexOf.call(a, x)), or adds its
 * own. *)
type protos = { strings : Js_value.obj; arrays : Js_value.obj; objects : Js_value.obj; functions : Js_value.obj; regexps : Js_value.obj; numbers : Js_value.obj; errors : (string * Js_value.obj) list }

(* an error's prototype among [errors], the one of its kind, found by
 * its name (TypeError.prototype); None for what is not an error *)
val error_proto : (string * Js_value.obj) list -> Js_value.obj -> Js_value.obj option

(* what hasOwnProperty puts before the property's name when it asks a
 * host object. A host keeps what a script put on it itself (an
 * element's properties), and answers true for those. *)
val own_query : string

(* an iterator over these values, with next(), and which is itself its
 * own [Symbol.iterator]() *)
val iterator : Js_value.value list -> Js_value.value

(* a RegExp object of [re], with the prototype [proto], as a literal
 * makes *)
val regexp_value : Js_value.obj -> Js_regexp.t -> Js_value.value

(* What the interpreter does for the built-ins: [call] calls a
 * function; [get] and [put] read and write a property (for an array's
 * method on what is only like an array); [items] gives the items of
 * what can be gone through (Array.from); [compile] makes a function
 * from the text of its parameters and its body (new Function). The
 * record also says where console writes ([log]), Math.random's
 * [seed], and Date's clock [now] (milliseconds since 1970). It is a
 * record because eight arguments were more than mini-ml's arm32 takes
 * (7). *)
type host = {
  call : Js_value.value -> this:Js_value.value -> Js_value.value list -> Js_value.value;
  get : Js_value.value -> string -> Js_value.value;
  put : Js_value.value -> string -> Js_value.value -> unit;
  items : Js_value.value -> Js_value.value list;
  compile : async:bool -> string -> string -> Js_value.value;
  log : string -> unit;
  seed : int;
  now : unit -> float;
}

(* [install host define] [define]s every global, and gives the
 * prototypes *)
val install : host -> (string -> Js_value.value -> unit) -> protos
