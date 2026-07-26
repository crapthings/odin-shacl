package shacl

import "core:strings"
import rdf "odin-rdf:rdf"

// Error_Code reports validation setup, input, profile, limit, and allocation
// outcomes. A successful validation has code None even when the report has
// violations; use Report.conforms for that distinction.
Error_Code :: enum {
	None,
	Invalid_Option,
	Invalid_Data_Triple,
	Invalid_Shape_Triple,
	Data_Limit,
	Shape_Limit,
	Focus_Node_Limit,
	Class_Path_Limit,
	Result_Limit,
	Ill_Formed_Shape,
	Unsupported_Shape,
	Out_Of_Memory,
}

// error_message returns a stable, allocation-free description of an outcome.
error_message :: proc(code: Error_Code) -> string {
	switch code {
	case .None:                return "no error"
	case .Invalid_Option:      return "validation option must not be negative"
	case .Invalid_Data_Triple: return "data graph contains an invalid RDF triple"
	case .Invalid_Shape_Triple:return "shapes graph contains an invalid RDF triple"
	case .Data_Limit:          return "data graph triple limit reached"
	case .Shape_Limit:         return "shapes graph triple or node-shape limit reached"
	case .Focus_Node_Limit:    return "focus-node limit reached"
	case .Class_Path_Limit:    return "class-hierarchy traversal limit reached"
	case .Result_Limit:        return "validation-result limit reached"
	case .Ill_Formed_Shape:    return "shape is ill-formed for the supported profile"
	case .Unsupported_Shape:   return "shape uses a SHACL construct outside the supported profile"
	case .Out_Of_Memory:       return "out of memory"
	}
	return "unknown error"
}

// Constraint_Component identifies the SHACL Core constraint component that
// produced a result in the supported profile.
Constraint_Component :: enum {
	Min_Count,
	Max_Count,
	Datatype,
	Node_Kind,
}

// Severity is deliberately fixed to SHACL's default sh:Violation in the first
// profile. Custom severities are not silently accepted.
Severity :: enum { Violation }

// Result is one owned, deterministic validation result. value is present only
// for value-node constraints; minCount and maxCount results leave it absent.
Result :: struct {
	focus_node:                 rdf.Term,
	result_path:                rdf.Term,
	has_value:                  bool,
	value:                      rdf.Term,
	source_shape:               rdf.Term,
	source_constraint_component: Constraint_Component,
	severity:                   Severity,
}

// Report owns every string referenced by its results. It remains usable after
// the caller releases parser buffers or input collectors, until destroy is
// called. Failed validation returns an empty report.
Report :: struct {
	conforms: bool,
	results:  [dynamic]Result,
	owned:    [dynamic]string,
}

// destroy releases all report storage. It is safe to call on a zero Report.
destroy :: proc(report: ^Report) {
	for value in report.owned do delete(value)
	delete(report.owned)
	delete(report.results)
	report^ = {}
}

@(private) init_report :: proc(report: ^Report) {
	destroy(report)
	report^ = Report{conforms = true, results = make([dynamic]Result), owned = make([dynamic]string)}
}

@(private) discard_owned_from :: proc(report: ^Report, start: int) {
	for index in start..<len(report.owned) do delete(report.owned[index])
	resize(&report.owned, start)
}

@(private) copy_string :: proc(report: ^Report, value: string) -> (string, Error_Code) {
	if len(value) == 0 do return "", .None
	cloned, clone_error := strings.clone(value)
	if clone_error != nil do return "", .Out_Of_Memory
	if _, append_error := append(&report.owned, cloned); append_error != nil {
		delete(cloned)
		return "", .Out_Of_Memory
	}
	return cloned, .None
}

@(private) copy_term :: proc(report: ^Report, term: rdf.Term) -> (rdf.Term, Error_Code) {
	result := term
	error: Error_Code
	result.value, error = copy_string(report, term.value)
	if error != .None do return {}, error
	result.language, error = copy_string(report, term.language)
	if error != .None do return {}, error
	result.datatype, error = copy_string(report, term.datatype)
	if error != .None do return {}, error
	return result, .None
}

@(private) append_result :: proc(report: ^Report, result: Result, max_results: int) -> Error_Code {
	if len(report.results) >= max_results do return .Result_Limit
	owned_start := len(report.owned)
	stored := result
	error: Error_Code
	stored.focus_node, error = copy_term(report, result.focus_node)
	if error != .None { discard_owned_from(report, owned_start); return error }
	stored.result_path, error = copy_term(report, result.result_path)
	if error != .None { discard_owned_from(report, owned_start); return error }
	stored.source_shape, error = copy_term(report, result.source_shape)
	if error != .None { discard_owned_from(report, owned_start); return error }
	if result.has_value {
		stored.value, error = copy_term(report, result.value)
		if error != .None { discard_owned_from(report, owned_start); return error }
	}
	if _, append_error := append(&report.results, stored); append_error != nil {
		discard_owned_from(report, owned_start)
		return .Out_Of_Memory
	}
	report.conforms = false
	return .None
}
