module reflect

fn test_docs() {
	info := type_info[FieldInfo](type_path[FieldInfo]())
	$if volery_reflect_docs ? {
		assert info.docs.starts_with('FieldInfo')
		i := info.field_index('docs')?
		assert info.fields[i].docs.contains('doc comment')
		assert docs_of('reflect::TypeDocs<x>')?.docs.starts_with('TypeDocs')
	} $else {
		assert info.docs == '' && info.fields.all(it.docs == '')
		assert docs_of('reflect::FieldInfo') == none
	}
}
