.pragma library

// Hands the running Service to the bar icon and the dropdown. Omarchy only
// looks up a plugin's service for widgets on its built-in bar; under a
// replacement bar the lookup returns nothing, so the plugin shares it here.
var service = null

// The running instance's note of the screen (Model.noteText: what's on it and
// whose), kept current. A plugin reload keeps this module, so the instance
// that replaces it reads it here at once; a shell restart reads the same note
// from $XDG_RUNTIME_DIR. Null when there's none, or when the teardown of a
// Locus being disabled or removed writes the file instead. Declared here: a
// .pragma library module refuses writes to anything it doesn't declare.
var note = null

// When the last IP lookup that answered came back (ms; 0 for none): a plugin
// reload doesn't send it again within three hours.
var detectedAt = 0

// Whether this shell session has said that commands from before 2.0.4 found
// in the settings files no longer run: once, not at every reload.
var commandsNoticed = false

// The same for location detection left on in locus.json (from 2.0.4 it's set
// on each computer, in the state file).
var autoLocationNoticed = false
