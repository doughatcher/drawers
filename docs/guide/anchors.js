// Preserve bookmarks from the original Mac guide.
if (/^#(start|apps|launcher|size|terminal|drop|icons|keys|recovery)$/.test(location.hash)) {
  location.replace("mac/" + location.hash);
}
