.pragma library

// Hands the running Service to the bar icon and the dropdown. Omarchy only
// looks up a plugin's service for widgets on its built-in bar; under a
// replacement bar the lookup returns nothing, so the plugin shares it here.
var service = null

// When a Locus instance's teardown last took its own tint off the screen
// (ms; 0 for never). A plugin reload keeps this module, so the instance that
// replaces it can tell that cleanup from a hand turning the tint off.
// Declared here: a .pragma library module refuses writes to anything it
// doesn't declare.
var clearedAt = 0

// The last temperature a Locus instance set (null for none yet). Survives a
// plugin reload, so the new instance recognizes its own tint at the first look.
var lastApplied = null

// Whether Locus's own dimming is on the screen (null for unknown). Its
// teardown takes the dimming off and says so here, so the next instance
// doesn't send gamma again for nothing; a shell restart reads the
// $XDG_RUNTIME_DIR/locus-last note instead (R3-L3).
var dimLeft = null

// Whether a preview was showing when the last instance's teardown ran. A
// preview's value is far from Locus's level, so the next instance's first look
// mustn't take a reading "between" the two for its own (R9-L2: an outside tint
// set during the preview was cleared after a reload).
var previewAtTeardown = false

// When the last IP lookup that answered came back (ms; 0 for none): a plugin
// reload doesn't send it again within three hours (R9-FF3).
var detectedAt = 0
