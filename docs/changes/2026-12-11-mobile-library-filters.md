# Add library filters for iPhone and iPad

The Browse tab gains a native Filters sheet with watch status, genre, decade, resolution, HDR, video and audio formats, and audio channels. The API's facets drive the choices. Opening a genre from search keeps that genre on Clear Filters. Sort gains Shuffle, and changing the sort resets the direction.

Facet load failures use the existing page loader and retry UI. Checked the source diff. Apple builds and simulator checks were unavailable in this environment.
