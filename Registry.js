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
