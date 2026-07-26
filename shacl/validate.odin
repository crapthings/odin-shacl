package shacl

import "core:sort"
import "core:strings"
import rdf "odin-rdf:rdf"

// Options bounds every retained or traversed validation surface. A zero field
// selects its documented finite default; a negative field is rejected.
Options :: struct {
	max_data_triples:  int,
	max_shape_triples: int,
	max_node_shapes:   int,
	max_focus_nodes:   int,
	max_class_steps:   int,
	max_results:       int,
}

@(private) DEFAULT_MAX_DATA_TRIPLES  :: 100_000
@(private) DEFAULT_MAX_SHAPE_TRIPLES :: 20_000
@(private) DEFAULT_MAX_NODE_SHAPES   :: 1_024
@(private) DEFAULT_MAX_FOCUS_NODES   :: 100_000
@(private) DEFAULT_MAX_CLASS_STEPS   :: 4_096
@(private) DEFAULT_MAX_RESULTS       :: 10_000

@(private) Node_Shape :: struct {
	node:       rdf.Term,
	targets:    [dynamic]rdf.Term,
	properties: [dynamic]rdf.Term,
}

@(private) Property_Shape :: struct {
	node:          rdf.Term,
	path:          rdf.Term,
	has_path:      bool,
	has_min_count: bool,
	min_count:     int,
	has_max_count: bool,
	max_count:     int,
	has_datatype:  bool,
	datatype:      rdf.Term,
	has_node_kind: bool,
	node_kind:     rdf.Term,
}

@(private) effective_options :: proc(options: Options) -> (Options, Error_Code) {
	if options.max_data_triples < 0 || options.max_shape_triples < 0 || options.max_node_shapes < 0 || options.max_focus_nodes < 0 || options.max_class_steps < 0 || options.max_results < 0 do return {}, .Invalid_Option
	result := options
	if result.max_data_triples == 0 do result.max_data_triples = DEFAULT_MAX_DATA_TRIPLES
	if result.max_shape_triples == 0 do result.max_shape_triples = DEFAULT_MAX_SHAPE_TRIPLES
	if result.max_node_shapes == 0 do result.max_node_shapes = DEFAULT_MAX_NODE_SHAPES
	if result.max_focus_nodes == 0 do result.max_focus_nodes = DEFAULT_MAX_FOCUS_NODES
	if result.max_class_steps == 0 do result.max_class_steps = DEFAULT_MAX_CLASS_STEPS
	if result.max_results == 0 do result.max_results = DEFAULT_MAX_RESULTS
	return result, .None
}

@(private) term_equal :: proc(left, right: rdf.Term) -> bool {
	return left.kind == right.kind && left.value == right.value && left.language == right.language && left.datatype == right.datatype && left.scope == right.scope
}

@(private) term_compare :: proc(left, right: rdf.Term) -> int {
	if left.kind < right.kind do return -1
	if left.kind > right.kind do return 1
	if result := strings.compare(left.value, right.value); result != 0 do return result
	if result := strings.compare(left.language, right.language); result != 0 do return result
	if result := strings.compare(left.datatype, right.datatype); result != 0 do return result
	if left.scope < right.scope do return -1
	if left.scope > right.scope do return 1
	return 0
}

@(private) is_iri :: proc(term: rdf.Term, value: string) -> bool {
	return term.kind == .IRI && term.value == value
}

@(private) contains_term :: proc(values: []rdf.Term, expected: rdf.Term) -> bool {
	for value in values do if term_equal(value, expected) do return true
	return false
}

@(private) append_unique_term :: proc(values: ^[dynamic]rdf.Term, value: rdf.Term) -> Error_Code {
	if contains_term(values^[:], value) do return .None
	if _, append_error := append(values, value); append_error != nil do return .Out_Of_Memory
	return .None
}

@(private) destroy_node_shapes :: proc(node_shapes: ^[dynamic]Node_Shape) {
	for index in 0..<len(node_shapes^) {
		delete(node_shapes[index].targets)
		delete(node_shapes[index].properties)
	}
	delete(node_shapes^)
}

@(private) node_shape_index :: proc(node_shapes: []Node_Shape, node: rdf.Term) -> int {
	for index in 0..<len(node_shapes) do if term_equal(node_shapes[index].node, node) do return index
	return -1
}

@(private) add_node_shape :: proc(node_shapes: ^[dynamic]Node_Shape, node: rdf.Term, max_node_shapes: int) -> Error_Code {
	if node_shape_index(node_shapes^[:], node) >= 0 do return .None
	if len(node_shapes^) >= max_node_shapes do return .Shape_Limit
	shape := Node_Shape{node = node, targets = make([dynamic]rdf.Term), properties = make([dynamic]rdf.Term)}
	if _, append_error := append(node_shapes, shape); append_error != nil {
		delete(shape.targets)
		delete(shape.properties)
		return .Out_Of_Memory
	}
	return .None
}

@(private) shape_predicate_is_supported :: proc(predicate: rdf.Term) -> bool {
	return is_iri(predicate, RDF_TYPE) || is_iri(predicate, SH_TARGET_CLASS) || is_iri(predicate, SH_PROPERTY)
}

@(private) property_predicate_is_supported :: proc(predicate: rdf.Term) -> bool {
	return is_iri(predicate, RDF_TYPE) || is_iri(predicate, SH_PATH) || is_iri(predicate, SH_MIN_COUNT) || is_iri(predicate, SH_MAX_COUNT) || is_iri(predicate, SH_DATATYPE) || is_iri(predicate, SH_NODE_KIND)
}

@(private) validate_input :: proc(data, shapes: []rdf.Triple, options: Options) -> Error_Code {
	if len(data) > options.max_data_triples do return .Data_Limit
	if len(shapes) > options.max_shape_triples do return .Shape_Limit
	for triple in data do if rdf.validate_triple_structure(triple) != .None do return .Invalid_Data_Triple
	for triple in shapes do if rdf.validate_triple_structure(triple) != .None do return .Invalid_Shape_Triple
	return .None
}

@(private) build_node_shapes :: proc(shapes: []rdf.Triple, options: Options) -> ([dynamic]Node_Shape, Error_Code) {
	result := make([dynamic]Node_Shape)
	for triple in shapes {
		if !is_iri(triple.predicate, RDF_TYPE) || !is_iri(triple.object, SH_NODE_SHAPE) do continue
		if error := add_node_shape(&result, triple.subject, options.max_node_shapes); error != .None {
			destroy_node_shapes(&result)
			return nil, error
		}
	}
	for shape_index in 0..<len(result) {
		shape := &result[shape_index]
		for triple in shapes {
			if !term_equal(triple.subject, shape.node) do continue
			if !shape_predicate_is_supported(triple.predicate) {
				if triple.predicate.kind == .IRI && strings.has_prefix(triple.predicate.value, SHACL_NAMESPACE) {
					destroy_node_shapes(&result)
					return nil, .Unsupported_Shape
				}
				continue
			}
			if is_iri(triple.predicate, RDF_TYPE) {
				if !is_iri(triple.object, SH_NODE_SHAPE) {
					destroy_node_shapes(&result)
					return nil, .Unsupported_Shape
				}
				continue
			}
			if is_iri(triple.predicate, SH_TARGET_CLASS) {
				if triple.object.kind == .Literal {
					destroy_node_shapes(&result)
					return nil, .Ill_Formed_Shape
				}
				if error := append_unique_term(&shape.targets, triple.object); error != .None {
					destroy_node_shapes(&result)
					return nil, error
				}
				continue
			}
			if is_iri(triple.predicate, SH_PROPERTY) {
				if triple.object.kind == .Literal {
					destroy_node_shapes(&result)
					return nil, .Ill_Formed_Shape
				}
				if error := append_unique_term(&shape.properties, triple.object); error != .None {
					destroy_node_shapes(&result)
					return nil, error
				}
			}
		}
	}
	return result, .None
}

@(private) parse_non_negative_count :: proc(term: rdf.Term) -> (int, bool) {
	if term.kind != .Literal || len(term.language) > 0 || term.datatype != XSD_INTEGER do return 0, false
	if len(term.value) == 0 do return 0, false
	start := 0
	if term.value[0] == '+' {
		start = 1
	} else if term.value[0] == '-' {
		return 0, false
	}
	if start >= len(term.value) do return 0, false
	value := 0
	for index in start..<len(term.value) {
		byte := term.value[index]
		if byte < '0' || byte > '9' do return 0, false
		digit := int(byte - '0')
		// Counts greater than the maximum admitted data graph can never affect
		// the bounded profile usefully. Reject them before machine-int overflow.
		if value > DEFAULT_MAX_DATA_TRIPLES / 10 || (value == DEFAULT_MAX_DATA_TRIPLES / 10 && digit > DEFAULT_MAX_DATA_TRIPLES % 10) do return 0, false
		value = value * 10 + digit
	}
	return value, true
}

@(private) parse_property_shape :: proc(shapes: []rdf.Triple, node: rdf.Term) -> (Property_Shape, Error_Code) {
	result := Property_Shape{node = node}
	for triple in shapes {
		if !term_equal(triple.subject, node) do continue
		if !property_predicate_is_supported(triple.predicate) {
			if triple.predicate.kind == .IRI && strings.has_prefix(triple.predicate.value, SHACL_NAMESPACE) do return {}, .Unsupported_Shape
			continue
		}
		if is_iri(triple.predicate, RDF_TYPE) {
			// sh:PropertyShape is optional in SHACL syntax, and carries no extra
			// behavior in this profile. Any other SHACL type is unsupported.
			if !is_iri(triple.object, SHACL_NAMESPACE + "PropertyShape") do return {}, .Unsupported_Shape
			continue
		}
		if is_iri(triple.predicate, SH_PATH) {
			if result.has_path || triple.object.kind != .IRI do return {}, .Ill_Formed_Shape
			result.path, result.has_path = triple.object, true
			continue
		}
		if is_iri(triple.predicate, SH_MIN_COUNT) {
			if result.has_min_count do return {}, .Ill_Formed_Shape
			value, valid := parse_non_negative_count(triple.object)
			if !valid do return {}, .Ill_Formed_Shape
			result.min_count, result.has_min_count = value, true
			continue
		}
		if is_iri(triple.predicate, SH_MAX_COUNT) {
			if result.has_max_count do return {}, .Ill_Formed_Shape
			value, valid := parse_non_negative_count(triple.object)
			if !valid do return {}, .Ill_Formed_Shape
			result.max_count, result.has_max_count = value, true
			continue
		}
		if is_iri(triple.predicate, SH_DATATYPE) {
			if result.has_datatype || triple.object.kind != .IRI do return {}, .Ill_Formed_Shape
			if triple.object.value != XSD_STRING && triple.object.value != XSD_INTEGER do return {}, .Unsupported_Shape
			result.datatype, result.has_datatype = triple.object, true
			continue
		}
		if is_iri(triple.predicate, SH_NODE_KIND) {
			if result.has_node_kind || !is_iri(triple.object, SH_IRI) && !is_iri(triple.object, SH_BLANK_NODE) && !is_iri(triple.object, SH_LITERAL) do return {}, .Unsupported_Shape
			result.node_kind, result.has_node_kind = triple.object, true
		}
	}
	if !result.has_path do return {}, .Ill_Formed_Shape
	if result.has_min_count && result.has_max_count && result.min_count > result.max_count do return {}, .Ill_Formed_Shape
	return result, .None
}

@(private) term_is_xsd_integer :: proc(term: rdf.Term) -> bool {
	if term.kind != .Literal || len(term.language) > 0 || term.datatype != XSD_INTEGER || len(term.value) == 0 do return false
	start := 0
	if term.value[0] == '+' || term.value[0] == '-' do start = 1
	if start >= len(term.value) do return false
	for index in start..<len(term.value) do if term.value[index] < '0' || term.value[index] > '9' do return false
	return true
}

@(private) matches_datatype :: proc(value, datatype: rdf.Term) -> bool {
	if value.kind != .Literal || len(value.language) > 0 || value.datatype != datatype.value do return false
	if datatype.value == XSD_STRING do return true
	if datatype.value == XSD_INTEGER do return term_is_xsd_integer(value)
	return false
}

@(private) matches_node_kind :: proc(value, expected: rdf.Term) -> bool {
	if expected.value == SH_IRI do return value.kind == .IRI
	if expected.value == SH_BLANK_NODE do return value.kind == .Blank_Node
	if expected.value == SH_LITERAL do return value.kind == .Literal
	return false
}

@(private) class_path_contains :: proc(data: []rdf.Triple, start, target: rdf.Term, max_steps: int) -> (bool, Error_Code) {
	if term_equal(start, target) do return true, .None
	queue := make([dynamic]rdf.Term)
	defer delete(queue)
	if _, append_error := append(&queue, start); append_error != nil do return false, .Out_Of_Memory
	for index := 0; index < len(queue); index += 1 {
		current := queue[index]
		for triple in data {
			if !is_iri(triple.predicate, RDFS_SUBCLASS) || !term_equal(triple.subject, current) || triple.object.kind == .Literal do continue
			if term_equal(triple.object, target) do return true, .None
			if contains_term(queue[:], triple.object) do continue
			if len(queue) >= max_steps do return false, .Class_Path_Limit
			if _, append_error := append(&queue, triple.object); append_error != nil do return false, .Out_Of_Memory
		}
	}
	return false, .None
}

@(private) collect_focus_nodes :: proc(data: []rdf.Triple, target: rdf.Term, max_focus_nodes, max_class_steps: int) -> ([dynamic]rdf.Term, Error_Code) {
	result := make([dynamic]rdf.Term)
	for triple in data {
		if !is_iri(triple.predicate, RDF_TYPE) do continue
		matches, error := class_path_contains(data, triple.object, target, max_class_steps)
		if error != .None { delete(result); return nil, error }
		if !matches || contains_term(result[:], triple.subject) do continue
		if len(result) >= max_focus_nodes { delete(result); return nil, .Focus_Node_Limit }
		if _, append_error := append(&result, triple.subject); append_error != nil { delete(result); return nil, .Out_Of_Memory }
	}
	return result, .None
}

@(private) is_unique_property_value :: proc(data: []rdf.Triple, until: int, focus, path, value: rdf.Term) -> bool {
	for index in 0..<until {
		triple := data[index]
		if term_equal(triple.subject, focus) && term_equal(triple.predicate, path) && term_equal(triple.object, value) do return false
	}
	return true
}

@(private) validate_property :: proc(report: ^Report, data: []rdf.Triple, focus: rdf.Term, property: Property_Shape, max_results: int) -> Error_Code {
	count := 0
	for index in 0..<len(data) {
		triple := data[index]
		if !term_equal(triple.subject, focus) || !term_equal(triple.predicate, property.path) || !is_unique_property_value(data, index, focus, property.path, triple.object) do continue
		count += 1
		if property.has_datatype && !matches_datatype(triple.object, property.datatype) {
			if error := append_result(report, {focus_node = focus, result_path = property.path, has_value = true, value = triple.object, source_shape = property.node, source_constraint_component = .Datatype, severity = .Violation}, max_results); error != .None do return error
		}
		if property.has_node_kind && !matches_node_kind(triple.object, property.node_kind) {
			if error := append_result(report, {focus_node = focus, result_path = property.path, has_value = true, value = triple.object, source_shape = property.node, source_constraint_component = .Node_Kind, severity = .Violation}, max_results); error != .None do return error
		}
	}
	if property.has_min_count && count < property.min_count {
		if error := append_result(report, {focus_node = focus, result_path = property.path, source_shape = property.node, source_constraint_component = .Min_Count, severity = .Violation}, max_results); error != .None do return error
	}
	if property.has_max_count && count > property.max_count {
		if error := append_result(report, {focus_node = focus, result_path = property.path, source_shape = property.node, source_constraint_component = .Max_Count, severity = .Violation}, max_results); error != .None do return error
	}
	return .None
}

@(private) result_compare :: proc(left, right: Result) -> int {
	if result := term_compare(left.focus_node, right.focus_node); result != 0 do return result
	if result := term_compare(left.result_path, right.result_path); result != 0 do return result
	if left.source_constraint_component < right.source_constraint_component do return -1
	if left.source_constraint_component > right.source_constraint_component do return 1
	if result := term_compare(left.source_shape, right.source_shape); result != 0 do return result
	if left.has_value != right.has_value do return left.has_value ? 1 : -1
	if left.has_value do return term_compare(left.value, right.value)
	return 0
}

@(private) report_sort_interface :: proc(report: ^Report) -> sort.Interface {
	return sort.Interface{
		collection = rawptr(report),
		len = proc(it: sort.Interface) -> int { return len((cast(^Report)it.collection).results) },
		less = proc(it: sort.Interface, i, j: int) -> bool {
			report := cast(^Report)it.collection
			return result_compare(report.results[i], report.results[j]) < 0
		},
		swap = proc(it: sort.Interface, i, j: int) {
			report := cast(^Report)it.collection
			report.results[i], report.results[j] = report.results[j], report.results[i]
		},
	}
}

// validate evaluates the supported SHACL Core subset against default-graph RDF
// triples. It supports NodeShapes with targetClass, simple IRI property paths,
// minCount, maxCount, datatype (xsd:string/xsd:integer), and nodeKind.
//
// The data and shapes slices are borrowed only for this call. The returned
// Report owns its result terms and is sorted deterministically. A valid graph
// that violates constraints returns Error_Code.None with report.conforms false.
// Unknown SHACL constructs, complex paths, custom severities, and SHACL-SPARQL
// return an explicit profile error rather than changing validation semantics.
validate :: proc(data, shapes: []rdf.Triple, report: ^Report, options: Options = {}) -> Error_Code {
	effective, option_error := effective_options(options)
	if option_error != .None {
		destroy(report)
		return option_error
	}
	init_report(report)
	if input_error := validate_input(data, shapes, effective); input_error != .None {
		destroy(report)
		return input_error
	}
	node_shapes, shape_error := build_node_shapes(shapes, effective)
	if shape_error != .None {
		destroy(report)
		return shape_error
	}
	defer destroy_node_shapes(&node_shapes)
	for node_shape in node_shapes {
		for target in node_shape.targets {
			focus_nodes, focus_error := collect_focus_nodes(data, target, effective.max_focus_nodes, effective.max_class_steps)
			if focus_error != .None {
				destroy(report)
				return focus_error
			}
			for property_node in node_shape.properties {
				property, property_error := parse_property_shape(shapes, property_node)
				if property_error != .None {
					delete(focus_nodes)
					destroy(report)
					return property_error
				}
				for focus in focus_nodes {
					if validation_error := validate_property(report, data, focus, property, effective.max_results); validation_error != .None {
						delete(focus_nodes)
						destroy(report)
						return validation_error
					}
				}
			}
			delete(focus_nodes)
		}
	}
	sort.sort(report_sort_interface(report))
	return .None
}
