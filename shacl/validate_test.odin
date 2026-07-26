package shacl

import "core:testing"
import rdf "odin-rdf:rdf"

@(private) term :: proc(value: string) -> rdf.Term { return rdf.iri(value) }

@(private) shape_term :: proc(value: string) -> rdf.Term {
	switch value {
	case "NodeShape":     return rdf.iri(SH_NODE_SHAPE)
	case "PropertyShape": return rdf.iri(SHACL_NAMESPACE + "PropertyShape")
	case "targetClass":   return rdf.iri(SH_TARGET_CLASS)
	case "property":      return rdf.iri(SH_PROPERTY)
	case "path":          return rdf.iri(SH_PATH)
	case "minCount":      return rdf.iri(SH_MIN_COUNT)
	case "maxCount":      return rdf.iri(SH_MAX_COUNT)
	case "datatype":      return rdf.iri(SH_DATATYPE)
	case "nodeKind":      return rdf.iri(SH_NODE_KIND)
	case "IRI":           return rdf.iri(SH_IRI)
	case "pattern":       return rdf.iri(SHACL_NAMESPACE + "pattern")
	}
	return {}
}

@(private) has_result :: proc(report: ^Report, focus, path, source: rdf.Term, component: Constraint_Component, has_value: bool) -> bool {
	for result in report.results {
		if term_equal(result.focus_node, focus) && term_equal(result.result_path, path) && term_equal(result.source_shape, source) && result.source_constraint_component == component && result.has_value == has_value do return true
	}
	return false
}

@(test)
test_validation_reports_bounded_core_violations_deterministically :: proc(t: ^testing.T) {
	person, worker := term("Person"), term("Worker")
	ada, bea, cora := term("ada"), term("bea"), term("cora")
	email, employee_id := term("email"), term("employeeId")
	data := [12]rdf.Triple{
		{ada, rdf.iri(RDF_TYPE), person},
		{ada, email, term("mailbox/ada")},
		{ada, employee_id, rdf.typed_literal("7", XSD_INTEGER)},
		{bea, rdf.iri(RDF_TYPE), person},
		{bea, email, rdf.literal("not-an-iri")},
		{bea, employee_id, rdf.literal("ID-2")},
		{cora, rdf.iri(RDF_TYPE), worker},
		{worker, rdf.iri(RDFS_SUBCLASS), person},
		{cora, employee_id, rdf.typed_literal("8", XSD_INTEGER)},
		{cora, employee_id, rdf.typed_literal("9", XSD_INTEGER)},
		// Duplicate values do not change SHACL's set-based property-value count.
		{cora, employee_id, rdf.typed_literal("9", XSD_INTEGER)},
		{term("ignored"), term("annotation"), rdf.literal("outside the target")},
	}
	person_shape, email_shape, identifier_shape := term("PersonShape"), term("EmailShape"), term("IdentifierShape")
	shapes := [12]rdf.Triple{
		{person_shape, rdf.iri(RDF_TYPE), shape_term("NodeShape")},
		{person_shape, shape_term("targetClass"), person},
		{person_shape, shape_term("property"), email_shape},
		{person_shape, shape_term("property"), identifier_shape},
		{email_shape, shape_term("path"), email},
		{email_shape, shape_term("minCount"), rdf.typed_literal("1", XSD_INTEGER)},
		{email_shape, shape_term("nodeKind"), shape_term("IRI")},
		{identifier_shape, shape_term("path"), employee_id},
		{identifier_shape, shape_term("minCount"), rdf.typed_literal("1", XSD_INTEGER)},
		{identifier_shape, shape_term("maxCount"), rdf.typed_literal("1", XSD_INTEGER)},
		{identifier_shape, shape_term("datatype"), rdf.iri(XSD_INTEGER)},
		{identifier_shape, rdf.iri(RDF_TYPE), shape_term("PropertyShape")},
	}
	report: Report
	defer destroy(&report)
	testing.expect_value(t, validate(data[:], shapes[:], &report), Error_Code.None)
	testing.expect(t, !report.conforms)
	testing.expect_value(t, len(report.results), 4)
	testing.expect(t, has_result(&report, bea, email, email_shape, .Node_Kind, true))
	testing.expect(t, has_result(&report, bea, employee_id, identifier_shape, .Datatype, true))
	testing.expect(t, has_result(&report, cora, email, email_shape, .Min_Count, false))
	testing.expect(t, has_result(&report, cora, employee_id, identifier_shape, .Max_Count, false))
	// Result ordering is part of the report contract, independent of input order.
	testing.expect_value(t, report.results[0].focus_node.value, "bea")
	testing.expect_value(t, report.results[0].result_path.value, "email")
	testing.expect_value(t, report.results[1].focus_node.value, "bea")
	testing.expect_value(t, report.results[1].result_path.value, "employeeId")
	testing.expect_value(t, report.results[2].focus_node.value, "cora")
	testing.expect_value(t, report.results[2].result_path.value, "email")
	testing.expect_value(t, report.results[3].focus_node.value, "cora")
	testing.expect_value(t, report.results[3].result_path.value, "employeeId")
}

@(test)
test_unsupported_shacl_construct_is_an_error_not_a_false_pass :: proc(t: ^testing.T) {
	shape := term("Shape")
	shapes := [2]rdf.Triple{
		{shape, rdf.iri(RDF_TYPE), shape_term("NodeShape")},
		{shape, shape_term("pattern"), rdf.literal("[0-9]+")},
	}
	report: Report
	defer destroy(&report)
	testing.expect_value(t, validate(nil, shapes[:], &report), Error_Code.Unsupported_Shape)
	testing.expect(t, report.conforms == false)
	testing.expect_value(t, len(report.results), 0)
}

@(test)
test_xsd_integer_datatype_rejects_an_invalid_lexical_form :: proc(t: ^testing.T) {
	person, node := term("Person"), term("node")
	identifier, person_shape, identifier_shape := term("employeeId"), term("PersonShape"), term("IdentifierShape")
	data := [2]rdf.Triple{
		{node, rdf.iri(RDF_TYPE), person},
		{node, identifier, rdf.typed_literal("not-an-integer", XSD_INTEGER)},
	}
	shapes := [5]rdf.Triple{
		{person_shape, rdf.iri(RDF_TYPE), shape_term("NodeShape")},
		{person_shape, shape_term("targetClass"), person},
		{person_shape, shape_term("property"), identifier_shape},
		{identifier_shape, shape_term("path"), identifier},
		{identifier_shape, shape_term("datatype"), rdf.iri(XSD_INTEGER)},
	}
	report: Report
	defer destroy(&report)
	testing.expect_value(t, validate(data[:], shapes[:], &report), Error_Code.None)
	testing.expect(t, !report.conforms)
	testing.expect_value(t, len(report.results), 1)
	testing.expect_value(t, report.results[0].source_constraint_component, Constraint_Component.Datatype)
	testing.expect(t, report.results[0].has_value && report.results[0].value.value == "not-an-integer")
}

@(test)
test_result_limit_is_atomic :: proc(t: ^testing.T) {
	person, first_node, second_node := term("Person"), term("first"), term("second")
	email, person_shape, email_shape := term("email"), term("PersonShape"), term("EmailShape")
	data := [2]rdf.Triple{{first_node, rdf.iri(RDF_TYPE), person}, {second_node, rdf.iri(RDF_TYPE), person}}
	shapes := [5]rdf.Triple{
		{person_shape, rdf.iri(RDF_TYPE), shape_term("NodeShape")},
		{person_shape, shape_term("targetClass"), person},
		{person_shape, shape_term("property"), email_shape},
		{email_shape, shape_term("path"), email},
		{email_shape, shape_term("minCount"), rdf.typed_literal("1", XSD_INTEGER)},
	}
	report: Report
	defer destroy(&report)
	testing.expect_value(t, validate(data[:], shapes[:], &report, {max_results = -1}), Error_Code.Invalid_Option)
	testing.expect_value(t, validate(data[:], shapes[:], &report, {max_results = 1}), Error_Code.Result_Limit)
	testing.expect(t, !report.conforms)
	testing.expect_value(t, len(report.results), 0)
}
