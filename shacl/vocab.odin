// Package shacl validates a bounded, explicit SHACL Core profile.
package shacl

import vocab "odin-rdf:rdf/vocab"

// SHACL_NAMESPACE is the namespace used by the SHACL Core vocabulary.
SHACL_NAMESPACE :: "http://www.w3.org/ns/shacl#"

@(private) RDF_TYPE       :: vocab.RDF_TYPE
@(private) RDFS_SUBCLASS  :: vocab.RDFS_NAMESPACE + "subClassOf"
@(private) XSD_INTEGER    :: vocab.XSD_INTEGER
@(private) XSD_STRING     :: vocab.XSD_STRING

@(private) SH_NODE_SHAPE  :: SHACL_NAMESPACE + "NodeShape"
@(private) SH_PROPERTY    :: SHACL_NAMESPACE + "property"
@(private) SH_TARGET_CLASS :: SHACL_NAMESPACE + "targetClass"
@(private) SH_PATH        :: SHACL_NAMESPACE + "path"
@(private) SH_MIN_COUNT   :: SHACL_NAMESPACE + "minCount"
@(private) SH_MAX_COUNT   :: SHACL_NAMESPACE + "maxCount"
@(private) SH_DATATYPE    :: SHACL_NAMESPACE + "datatype"
@(private) SH_NODE_KIND   :: SHACL_NAMESPACE + "nodeKind"
@(private) SH_IRI         :: SHACL_NAMESPACE + "IRI"
@(private) SH_BLANK_NODE  :: SHACL_NAMESPACE + "BlankNode"
@(private) SH_LITERAL     :: SHACL_NAMESPACE + "Literal"
