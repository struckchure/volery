module reflect

// Doc-comment reflection (Bevy's `documentation` feature): with
// `-d volery_reflect_docs`, `TypeInfo.docs`, `FieldInfo.docs` and
// `TypeInfo.variant_docs` hold the doc comments of the engine's types, from
// the table `tools/reflect_docs.vsh` generates (V's comptime has no doc
// comments). They are empty otherwise.

// TypeDocs are one type's doc comments.
pub struct TypeDocs {
pub:
	docs     string
	fields   map[string]string
	variants map[string]string
}

// docs_of returns the doc comments of type path `path` (generic arguments
// ignored), or none.
pub fn docs_of(path string) ?TypeDocs {
	return type_docs(path.all_before('<'))
}
