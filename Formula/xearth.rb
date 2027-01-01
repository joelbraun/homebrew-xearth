class Xearth < Formula
  desc "Render the Earth as seen from space, shaded by the current sun position"
  homepage "https://xearth.org/"
  url "https://xearth.org/xearth-1.1.tar.gz"
  sha256 "bcb1407cc35b3f6dd3606b2c6072273b6a912cbd9ed1ae22fb2d26694541309c"
  # Free to use, modify and distribute for non-commercial purposes only
  license :cannot_represent
  revision 3

  depends_on "libx11"
  depends_on "libxt"
  depends_on :macos # markers and label use CoreText; xearth-wallpaper uses osascript and sips

  # Draw city markers and the label in PPM output too (upstream needs X11)
  patch :DATA

  def install
    # Skip imake. The source is K&R C, and gifout.c calls exit() undeclared.
    # ctype.h has to come before xearth.h, which defines its own isupper macro.
    system ENV.cc, "-std=gnu89", "-O2", "-include", "stdlib.h", "-include", "ctype.h",
           *Dir["*.c"], "-o", "xearth", "-lXt", "-lX11", "-lm",
           "-framework", "CoreGraphics", "-framework", "CoreText", "-framework", "CoreFoundation"
    bin.install "xearth"
    man1.install "xearth.man" => "xearth.1"

    (buildpath/"xearth-wallpaper").write <<~BASH
      #!/bin/bash
      # Render the Earth with xearth and set it as the wallpaper on all screens.
      #
      # Usage: xearth-wallpaper [xearth options]
      #
      # Without arguments, options are read from ~/.xearth-wallpaper. Quote values
      # that contain spaces; lines starting with # are ignored. For example:
      #   -pos "fixed 40 -95"
      #   -mag 0.8
      #   -markers
      #   -label
      set -euo pipefail

      xearth="#{opt_bin}/xearth"
      config="$HOME/.xearth-wallpaper"
      dir="$HOME/Library/Application Support/xearth"

      die() { echo "xearth-wallpaper: $*" >&2; exit 1; }

      opts=()
      if [[ $# -gt 0 ]]; then
        opts=("$@")
      elif [[ -f "$config" ]]; then
        # xargs splits words and honours quotes without evaluating anything
        parsed=$(sed '/^[[:space:]]*#/d' "$config" | /usr/bin/xargs -n1 printf '%s\\n') ||
          die "cannot parse $config"
        while IFS= read -r word; do
          [[ -n "$word" ]] && opts+=("$word")
        done <<< "$parsed"
      fi

      # screens[0] is the main display (the one with the menu bar)
      info=$(/usr/bin/osascript -l JavaScript -e '
        ObjC.import("AppKit");
        const s = $.NSScreen.screens.objectAtIndex(0);
        const k = s.backingScaleFactor;
        const u = $.NSWorkspace.sharedWorkspace.desktopImageURLForScreen(s);
        const p = u.isNil() ? "" : ObjC.unwrap(u.path);
        Math.round(s.frame.size.width * k) + " " + Math.round(s.frame.size.height * k) + "\\n" + p;
      ') || die "cannot get the screen size"
      size=${info%%$'\\n'*}
      current=${info#*$'\\n'}
      [[ "$size" =~ ^[1-9][0-9]*\\ [1-9][0-9]*$ ]] || die "unexpected screen size: $size"

      mkdir -p "$dir"
      tmp=$(mktemp -d "$dir/.tmp.XXXXXX")
      trap 'rm -rf "$tmp"' EXIT

      # xearth takes the size as a single "W H" argument. The output format goes
      # last so that it wins over the options.
      render() { "$xearth" -size "$size" ${opts[@]+"${opts[@]}"} "$@"; }

      # sips can exit 0 on failure, so check for the output as well
      to_png() {
        /usr/bin/sips -s format png "$1" --out "$tmp/earth.png" >/dev/null 2>&1 &&
          [[ -s "$tmp/earth.png" ]]
      }

      render -ppm > "$tmp/earth.ppm" || die "xearth failed"
      if ! to_png "$tmp/earth.ppm"; then
        render -gif -ncolors 256 > "$tmp/earth.gif" || die "xearth failed"
        to_png "$tmp/earth.gif" || die "sips could not convert the image"
      fi

      # Alternate between two fixed paths: macOS ignores updates to the same
      # path, but registers every unique path permanently in System Settings'
      # "Your Photos" list (and caches copies of each).
      if [[ "$current" == "$dir/earth-a.png" ]]; then
        frame="$dir/earth-b.png"
      else
        frame="$dir/earth-a.png"
      fi
      mv -f "$tmp/earth.png" "$frame"

      if ! /usr/bin/osascript -l JavaScript -e '
        ObjC.import("AppKit");
        function run(argv) {
          const url = $.NSURL.fileURLWithPath(argv[0]);
          const ws = $.NSWorkspace.sharedWorkspace;
          const screens = $.NSScreen.screens;
          for (let i = 0; i < screens.count; i++) {
            const s = screens.objectAtIndex(i);
            const err = Ref();
            if (!ws.setDesktopImageURLForScreenOptionsError(url, s, ws.desktopImageOptionsForScreen(s), err))
              throw new Error("cannot set wallpaper on screen " + i);
          }
        }
      ' "$frame" >/dev/null; then
        die "could not set the wallpaper"
      fi

      # Clean up legacy timestamped frames from earlier versions that are no
      # longer referenced by macOS.
      store="$HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist"
      shopt -s nullglob
      for old in "$dir"/earth-[0-9]*.png; do
        if ! LC_ALL=C grep -aqF "${old##*/}" "$store" 2>/dev/null; then
          rm -f "$old"
        fi
      done
    BASH
    bin.install "xearth-wallpaper"
  end

  def caveats
    <<~EOS
      xearth is licensed for non-commercial use only.

      To set the Earth as your wallpaper once, run:
        xearth-wallpaper
      The service does this every 5 minutes. It replaces your current wallpaper,
      so make a note of that first if you want to go back to it.

      Options are read from ~/.xearth-wallpaper; see `man xearth`.
    EOS
  end

  service do
    run opt_bin/"xearth-wallpaper"
    run_type :interval
    interval 300
    log_path var/"log/xearth-wallpaper.log"
    error_log_path var/"log/xearth-wallpaper.log"
  end

  test do
    output = shell_output("#{bin}/xearth -ppm -size 64,64").b
    assert output.start_with?("P6"), "expected a binary PPM"

    args = "-ppm -size 200,200 -nostars -noshade -pos fixed,0,0"
    (testpath/"markers").write "0 0 \"Null Island\"\n"
    plain = shell_output("#{bin}/xearth #{args}").b
    marked = shell_output("#{bin}/xearth #{args} -markers -markerfile markers").b
    assert_equal plain.bytesize, marked.bytesize
    refute_equal plain, marked
    labeled = shell_output("#{bin}/xearth #{args} -label").b
    assert_equal plain.bytesize, labeled.bytesize
    refute_equal plain, labeled
  end
end

__END__
--- a/cgmarkers.c
+++ b/cgmarkers.c
@@ -0,0 +1,381 @@
+/*
+ * cgmarkers.c
+ * marker and label drawing for PPM output, using CoreGraphics and CoreText (macOS);
+ * not part of the original xearth 1.1 distribution
+ *
+ * Copyright (C) 1989, 1990, 1993-1995, 1999 Kirk Lauritz Johnson
+ *
+ * Parts of the source code (as marked) are:
+ *   Copyright (C) 1989, 1990, 1991 by Jim Frost
+ *   Copyright (C) 1992 by Jamie Zawinski <jwz@lucid.com>
+ *
+ * Permission to use, copy, modify and freely distribute xearth for
+ * non-commercial and not-for-profit purposes is hereby granted
+ * without fee, provided that both the above copyright notice and this
+ * permission notice appear in all copies and in supporting
+ * documentation.
+ *
+ * Unisys Corporation holds worldwide patent rights on the Lempel Zev
+ * Welch (LZW) compression technique employed in the CompuServe GIF
+ * image file format as well as in other formats. Unisys has made it
+ * clear, however, that it does not require licensing or fees to be
+ * paid for freely distributed, non-commercial applications (such as
+ * xearth) that employ LZW/GIF technology. Those wishing further
+ * information about licensing the LZW patent should contact Unisys
+ * directly at (lzw_info@unisys.com) or by writing to
+ *
+ *   Unisys Corporation
+ *   Welch Licensing Department
+ *   M/S-C1SW19
+ *   P.O. Box 500
+ *   Blue Bell, PA 19424
+ *
+ * The author makes no representations about the suitability of this
+ * software for any purpose. It is provided "as is" without express or
+ * implied warranty.
+ *
+ * THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE,
+ * INCLUDING ALL IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS,
+ * IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, INDIRECT
+ * OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES WHATSOEVER RESULTING FROM
+ * LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT,
+ * NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF OR IN
+ * CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
+ */
+
+#include <CoreGraphics/CoreGraphics.h>
+#include <CoreText/CoreText.h>
+#include "xearth.h"
+#include "kljcpyrt.h"
+
+typedef struct
+{
+  int     visible;
+  double  x, y;                 /* CoreGraphics coordinates (y up) */
+} Spot;
+
+static int     project_marker _P((MarkerInfo *, double *, double *));
+static CTLineRef make_line _P((const char *, CTFontRef));
+static CGRect  label_rect _P((Spot *, int, double, double, double));
+static int     is_free _P((CGRect, CGRect *, int));
+static void    draw_text _P((CGContextRef, CTLineRef, double, double, double));
+static void    draw_markers _P((CGContextRef, CTFontRef, double));
+static void    draw_label _P((CGContextRef, CTFontRef, double));
+
+
+/* same projection as mark_location() in x11.c; returns zero if the
+ * marker is on the far side of the earth
+ */
+static int project_marker(minfo, x, y)
+     MarkerInfo *minfo;
+     double     *x;
+     double     *y;
+{
+  double lat, lon;
+  double pos[3];
+
+  lat = minfo->lat * (M_PI/180);
+  lon = minfo->lon * (M_PI/180);
+
+  pos[0] = sin(lon) * cos(lat);
+  pos[1] = sin(lat);
+  pos[2] = cos(lon) * cos(lat);
+
+  XFORM_ROTATE(pos, view_pos_info);
+
+  if (proj_type == ProjTypeOrthographic)
+  {
+    if (pos[2] <= 0) return 0;
+  }
+  else if (proj_type == ProjTypeMercator)
+  {
+    pos[0] = MERCATOR_X(pos[0], pos[2]);
+    pos[1] = MERCATOR_Y(pos[1]);
+  }
+  else /* (proj_type == ProjTypeCylindrical) */
+  {
+    pos[0] = CYLINDRICAL_X(pos[0], pos[2]);
+    pos[1] = CYLINDRICAL_Y(pos[1]);
+  }
+
+  *x = XPROJECT(pos[0]);
+  *y = hght - YPROJECT(pos[1]);
+
+  return ((*x >= 0) && (*x < wdth) && (*y >= 0) && (*y < hght));
+}
+
+
+static CTLineRef make_line(text, font)
+     const char *text;
+     CTFontRef   font;
+{
+  const void        *keys[2], *vals[2];
+  CFStringRef        str;
+  CFDictionaryRef    attrs;
+  CFAttributedStringRef astr;
+  CTLineRef          line;
+
+  str = CFStringCreateWithCString(NULL, text, kCFStringEncodingUTF8);
+  if (str == NULL)
+    str = CFStringCreateWithCString(NULL, text, kCFStringEncodingISOLatin1);
+  if (str == NULL) return NULL;
+
+  keys[0] = kCTFontAttributeName;
+  vals[0] = font;
+  keys[1] = kCTForegroundColorFromContextAttributeName;
+  vals[1] = kCFBooleanTrue;
+  attrs = CFDictionaryCreate(NULL, keys, vals, 2,
+                             &kCFTypeDictionaryKeyCallBacks,
+                             &kCFTypeDictionaryValueCallBacks);
+  astr = CFAttributedStringCreate(NULL, str, attrs);
+  line = CTLineCreateWithAttributedString(astr);
+
+  CFRelease(astr);
+  CFRelease(attrs);
+  CFRelease(str);
+
+  return line;
+}
+
+
+static CGRect label_rect(spot, align, w, h, gap)
+     Spot  *spot;
+     int    align;
+     double w, h, gap;
+{
+  switch (align)
+  {
+  case MarkerAlignLeft:
+    return CGRectMake(spot->x - gap - w, spot->y - h/2, w, h);
+  case MarkerAlignAbove:
+    return CGRectMake(spot->x - w/2, spot->y + gap, w, h);
+  case MarkerAlignBelow:
+    return CGRectMake(spot->x - w/2, spot->y - gap - h, w, h);
+  default:
+    return CGRectMake(spot->x + gap, spot->y - h/2, w, h);
+  }
+}
+
+
+static int is_free(r, used, n)
+     CGRect  r;
+     CGRect *used;
+     int     n;
+{
+  int i;
+
+  for (i=0; i<n; i++)
+    if (CGRectIntersectsRect(r, used[i])) return 0;
+
+  return 1;
+}
+
+
+/* draw white text with a black outline; (x, y) is the lower left corner
+ */
+static void draw_text(ctx, line, size, x, y)
+     CGContextRef ctx;
+     CTLineRef    line;
+     double       size, x, y;
+{
+  CGFloat ascent, descent, leading;
+
+  CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
+  CGContextSetLineWidth(ctx, size * 0.2);
+  CGContextSetTextDrawingMode(ctx, kCGTextStroke);
+  CGContextSetTextPosition(ctx, x, y + descent);
+  CGContextSetRGBFillColor(ctx, 0, 0, 0, 1);
+  CTLineDraw(line, ctx);
+  CGContextSetTextDrawingMode(ctx, kCGTextFill);
+  CGContextSetTextPosition(ctx, x, y + descent);
+  CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
+  CTLineDraw(line, ctx);
+}
+
+
+/* same text as draw_label() in x11.c
+ */
+static void draw_label(ctx, font, size)
+     CGContextRef ctx;
+     CTFontRef    font;
+     double       size;
+{
+  char      text[3][128];
+  char      xs[2], ys[2];
+  int       i, xo, yo;
+  double    w, h, x, y;
+  CGFloat   ascent, descent, leading;
+  CTLineRef line;
+
+  strftime(text[0], sizeof(text[0]), "%d %b %y %H:%M %Z",
+           localtime(&current_time));
+  sprintf(text[1], "view %.1f %c %.1f %c",
+          fabs(view_lat), ((view_lat < 0) ? 'S' : 'N'),
+          fabs(view_lon), ((view_lon < 0) ? 'W' : 'E'));
+  sprintf(text[2], "sun %.1f %c %.1f %c",
+          fabs(sun_lat), ((sun_lat < 0) ? 'S' : 'N'),
+          fabs(sun_lon), ((sun_lon < 0) ? 'W' : 'E'));
+
+  /* default to the lower right corner, one line height from the edges */
+  xs[0] = ys[0] = '-';
+  xo = yo = (int) size;
+  if ((labelpos != NULL) &&
+      (sscanf(labelpos, "%1[+-]%d%1[+-]%d", xs, &xo, ys, &yo) != 4))
+  {
+    warning("label position must look like -5-5 or +5+5");
+    xs[0] = ys[0] = '-';
+    xo = yo = (int) size;
+  }
+
+  h = size * 1.3;
+  y = (ys[0] == '+') ? (hght - yo - h) : (yo + 2*h);
+
+  for (i=0; i<3; i++)
+  {
+    line = make_line(text[i], font);
+    if (line == NULL) continue;
+    w = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
+    x = (xs[0] == '+') ? xo : (wdth - xo - w);
+    draw_text(ctx, line, size, x, y - i*h);
+    CFRelease(line);
+  }
+}
+
+
+/* draw all visible markers
+ */
+static void draw_markers(ctx, font, size)
+     CGContextRef ctx;
+     CTFontRef    font;
+     double       size;
+{
+  static const int tries[] = { MarkerAlignRight, MarkerAlignLeft,
+                               MarkerAlignAbove, MarkerAlignBelow };
+  int       i, j, n, count, align;
+  double    rad, gap, w;
+  CGFloat   ascent, descent, leading;
+  Spot     *spots;
+  CGRect   *used, r;
+  CTLineRef line;
+
+  load_marker_info(markerfile);
+  for (count=0; marker_info[count].label != NULL; count++) ;
+  if (count == 0) return;
+
+  spots = (Spot *) calloc(count, sizeof(Spot));
+  used  = (CGRect *) malloc(sizeof(CGRect) * count * 2);
+  assert(spots != NULL && used != NULL);
+
+  rad  = size * 0.22;
+  gap  = size * 0.5;
+
+  /* dots first, so that labels can avoid all of them */
+  n = 0;
+  for (j=0; j<count; j++)
+  {
+    spots[j].visible = project_marker(&marker_info[j],
+                                      &spots[j].x, &spots[j].y);
+    if (!spots[j].visible) continue;
+
+    r = CGRectMake(spots[j].x - rad, spots[j].y - rad, rad*2, rad*2);
+    used[n++] = r;
+    CGContextSetLineWidth(ctx, size * 0.16);
+    CGContextSetRGBFillColor(ctx, 1, 0, 0, 1);
+    CGContextStrokeEllipseInRect(ctx, r);
+    CGContextFillEllipseInRect(ctx, r);
+  }
+
+  for (j=0; j<count; j++)
+  {
+    if (!spots[j].visible) continue;
+    line = make_line(marker_info[j].label, font);
+    if (line == NULL) continue;
+    w = CTLineGetTypographicBounds(line, &ascent, &descent, &leading);
+
+    /* an explicit alignment is always respected; otherwise use the
+     * first side that is free, or the right if none is
+     */
+    align = marker_info[j].align;
+    if (align == MarkerAlignDefault)
+    {
+      align = MarkerAlignRight;
+      for (i=0; i<4; i++)
+      {
+        r = label_rect(&spots[j], tries[i], w, ascent + descent, gap);
+        if (is_free(r, used, n))
+        {
+          align = tries[i];
+          break;
+        }
+      }
+    }
+    r = label_rect(&spots[j], align, w, ascent + descent, gap);
+    used[n++] = r;
+
+    draw_text(ctx, line, size, r.origin.x, r.origin.y);
+    CFRelease(line);
+  }
+
+  free(used);
+  free(spots);
+}
+
+
+/* draw markers and label, as enabled, into an image of wdth x hght RGB
+ * pixels
+ */
+void cg_annotate(rgb)
+     u_char *rgb;
+{
+  size_t          i, npix;
+  double          size;
+  u_char         *buf;
+  CGColorSpaceRef space;
+  CGContextRef    ctx;
+  CTFontRef       font;
+
+  npix = (size_t) wdth * hght;
+  buf  = (u_char *) malloc(npix * 4);
+  assert(buf != NULL);
+
+  for (i=0; i<npix; i++)
+  {
+    buf[i*4+0] = rgb[i*3+0];
+    buf[i*4+1] = rgb[i*3+1];
+    buf[i*4+2] = rgb[i*3+2];
+    buf[i*4+3] = 255;
+  }
+
+  space = CGColorSpaceCreateDeviceRGB();
+  ctx   = CGBitmapContextCreate(buf, wdth, hght, 8, (size_t) wdth * 4, space,
+                                (CGBitmapInfo) kCGImageAlphaNoneSkipLast);
+  if (ctx == NULL) fatal("unable to create drawing context");
+
+  /* scale with the image, so that labels are readable at any size */
+  size = hght / 90.0;
+  if (size < 10) size = 10;
+  font = CTFontCreateUIFontForLanguage(kCTFontUIFontEmphasizedSystem,
+                                       size, NULL);
+  assert(font != NULL);
+
+  CGContextSetLineJoin(ctx, kCGLineJoinRound);
+  CGContextSetRGBStrokeColor(ctx, 0, 0, 0, 1);
+  CGContextSetTextMatrix(ctx, CGAffineTransformIdentity);
+
+  if (do_markers) draw_markers(ctx, font, size);
+  if (do_label) draw_label(ctx, font, size);
+
+  CGContextFlush(ctx);
+  CGContextRelease(ctx);
+  CGColorSpaceRelease(space);
+  CFRelease(font);
+
+  for (i=0; i<npix; i++)
+  {
+    rgb[i*3+0] = buf[i*4+0];
+    rgb[i*3+1] = buf[i*4+1];
+    rgb[i*3+2] = buf[i*4+2];
+  }
+
+  free(buf);
+}
--- a/gif.c
+++ b/gif.c
@@ -56,6 +56,11 @@
 
 void gif_output()
 {
+  if (do_markers)
+    warning("markers not supported with GIF output");
+  if (do_label)
+    warning("labeling not supported with GIF output");
+
   compute_positions();
   scan_map();
   do_dots();
--- a/ppm.c
+++ b/ppm.c
@@ -51,6 +51,8 @@
 
 static FILE    *outs;
 static unsigned bytes_per_row;
+static u_char  *image;          /* whole image, if annotating it */
+static u_char  *next_row;
 
 
 void ppm_output()
@@ -59,7 +61,25 @@
   scan_map();
   do_dots();
   ppm_setup(stdout);
-  render(ppm_row);
+
+  if (do_markers || do_label)
+  {
+    /* these go on top, so collect the whole image before writing it
+     */
+    image = (u_char *) malloc((size_t) bytes_per_row * hght);
+    assert(image != NULL);
+    next_row = image;
+    render(ppm_row);
+    cg_annotate(image);
+    if (fwrite(image, bytes_per_row, hght, outs) != hght)
+      fatal("error writing PPM output");
+    free(image);
+    image = NULL;
+  }
+  else
+  {
+    render(ppm_row);
+  }
 }
 
 
@@ -76,6 +96,13 @@
 static int ppm_row(row)
      u_char *row;
 {
+  if (image != NULL)
+  {
+    memcpy(next_row, row, bytes_per_row);
+    next_row += bytes_per_row;
+    return 0;
+  }
+
   assert(fwrite(row, 1, bytes_per_row, outs) == bytes_per_row);
 
   return 0;
--- a/xearth.c
+++ b/xearth.c
@@ -104,6 +104,7 @@
 int      grid_big;              /* lon/lat grid line spacing   */
 int      grid_small;            /* dot spacing along grids     */
 int      do_label;              /* label image                 */
+char    *labelpos = NULL;       /* label position (PPM only)   */
 int      do_markers;            /* display markers (X only)    */
 char    *markerfile;            /* for user-spec. marker info  */
 int      wait_time;             /* wait time between redraw    */
@@ -488,6 +489,10 @@
 
   progname = argv[0];
 
+  /* unlike with X, markers are off unless asked for */
+  do_markers = 0;
+  markerfile = "built-in";
+
   for (i=1; i<argc; i++)
   {
     if (strcmp(argv[i], "-proj") == 0)
@@ -545,7 +550,6 @@
     else if (strcmp(argv[i], "-label") == 0)
     {
       do_label = 1;
-      warning("labeling not supported with GIF and PPM output");
     }
     else if (strcmp(argv[i], "-nolabel") == 0)
     {
@@ -555,12 +559,11 @@
     {
       i += 1;
       if (i >= argc) usage("missing arg to -labelpos");
-      warning("-labelpos not relevant for GIF or PPM output");
+      labelpos = argv[i];
     }
     else if (strcmp(argv[i], "-markers") == 0)
     {
       do_markers = 1;
-      warning("markers not supported with GIF and PPM output");
     }
     else if (strcmp(argv[i], "-nomarkers") == 0)
     {
@@ -570,7 +573,7 @@
     {
       i += 1;
       if (i >= argc) usage("missing arg to -markerfile");
-      warning("-markerfile not relevant for GIF or PPM output");
+      markerfile = argv[i];
     }
     else if (strcmp(argv[i], "-showmarkers") == 0)
     {
--- a/xearth.h
+++ b/xearth.h
@@ -238,6 +238,9 @@
   int   align;
 } MarkerInfo;
 
+/* cgmarkers.c */
+extern void cg_annotate _P((u_char *));
+
 /* dither.c */
 extern int     dither_ncolors;
 extern u_char *dither_colormap;
@@ -308,6 +311,7 @@
 extern int    grid_big;
 extern int    grid_small;
 extern int    do_label;
+extern char  *labelpos;
 extern int    do_markers;
 extern char  *markerfile;
 extern int    wait_time;
--- a/xearth.man
+++ b/xearth.man
@@ -327,6 +327,11 @@
 indicating the location of interesting places on the Earth's
 surface. Markers are enabled by default.
 
+This version has been modified to support markers and labels in PPM
+output as well. There, markers are disabled by default, and the label defaults
+to one line height from the lower right-hand corner. Neither is
+supported in GIF output.
+
 .TP
 .B \-markerfile \fIfile\fP
 Specify a file from which user-defined marker data (locations and
