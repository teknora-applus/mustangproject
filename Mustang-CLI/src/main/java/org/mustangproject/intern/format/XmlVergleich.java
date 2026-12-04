/*
 * This file is part of Featurepack E-Rechnung VT
 * Copyright by AM - Consulting GmbH 2025
 * License under /AppServer/XML/License-AMC.txt
 */
package org.mustangproject.intern.format;

import java.io.StringReader;
import java.util.ArrayList;
import java.util.List;

import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;

import org.w3c.dom.Attr;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.NamedNodeMap;
import org.w3c.dom.Node;
import org.xml.sax.InputSource;

/**
 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - kanonischer Vergleich zweier XML-Dokumente (z.B. CII aus Java
 * gegen CII aus dem Mapping). Gleich heisst: gleiche Elemente (Namespace + lokaler Name) in gleicher
 * Reihenfolge, gleiche Attribute (Reihenfolge egal), gleicher Text. Reine Leerraum-Textknoten zwischen
 * Elementen (Einrueckung) zaehlen nicht, Kommentare und Praefixe ebenfalls nicht.
 */
public final class XmlVergleich {

    private XmlVergleich() {
    }

    /** Liefert die Unterschiede (hoechstens {@code max}); leer = gleich. */
    public static List<String> vergleiche(String a, String b, int max) throws Exception {
        List<String> out = new ArrayList<>();
        Element ea = parse(a).getDocumentElement();
        Element eb = parse(b).getDocumentElement();
        vergleiche(ea, eb, "/" + name(ea), out, max);
        return out;
    }

    private static void vergleiche(Element a, Element b, String pfad, List<String> out, int max) {
        if (out.size() >= max) {
            return;
        }
        if (!name(a).equals(name(b)) || !ns(a).equals(ns(b))) {
            out.add(pfad + ": Element " + name(a) + " <> " + name(b));
            return;
        }
        NamedNodeMap aa = a.getAttributes();
        NamedNodeMap ab = b.getAttributes();
        for (int i = 0; i < aa.getLength(); i++) {
            Attr x = (Attr) aa.item(i);
            if (istNs(x)) {
                continue;
            }
            String vb = b.hasAttributeNS(x.getNamespaceURI(), x.getLocalName() != null ? x.getLocalName() : x.getName())
                    ? b.getAttributeNS(x.getNamespaceURI(), x.getLocalName() != null ? x.getLocalName() : x.getName())
                    : null;
            if (vb == null || !vb.equals(x.getValue())) {
                out.add(pfad + "/@" + x.getName() + ": '" + x.getValue() + "' <> " + (vb == null ? "fehlt" : "'" + vb + "'"));
            }
        }
        for (int i = 0; i < ab.getLength(); i++) {
            Attr y = (Attr) ab.item(i);
            if (istNs(y)) {
                continue;
            }
            String ln = y.getLocalName() != null ? y.getLocalName() : y.getName();
            if (!a.hasAttributeNS(y.getNamespaceURI(), ln)) {
                out.add(pfad + "/@" + y.getName() + ": fehlt <> '" + y.getValue() + "'");
            }
        }
        List<Node> ka = kinder(a);
        List<Node> kb = kinder(b);
        int n = Math.max(ka.size(), kb.size());
        for (int i = 0; i < n && out.size() < max; i++) {
            Node x = i < ka.size() ? ka.get(i) : null;
            Node y = i < kb.size() ? kb.get(i) : null;
            String unterPfad = pfad + "/" + (x != null ? bezeichnung(x) : bezeichnung(y)) + "[" + (i + 1) + "]";
            if (x == null || y == null) {
                out.add(unterPfad + ": " + (x == null ? "fehlt" : kurz(x)) + " <> " + (y == null ? "fehlt" : kurz(y)));
                continue;
            }
            if (x.getNodeType() != y.getNodeType()) {
                out.add(unterPfad + ": " + kurz(x) + " <> " + kurz(y));
                continue;
            }
            if (x.getNodeType() == Node.ELEMENT_NODE) {
                vergleiche((Element) x, (Element) y, unterPfad, out, max);
            } else if (!x.getNodeValue().equals(y.getNodeValue())) {
                out.add(unterPfad + ": '" + x.getNodeValue() + "' <> '" + y.getNodeValue() + "'");
            }
        }
    }

    /** Element- und Textkinder; reine Leerraum-Textknoten neben Elementen entfallen, benachbarte Texte werden zusammengefasst. */
    private static List<Node> kinder(Element e) {
        List<Node> roh = new ArrayList<>();
        boolean hatElement = false;
        for (Node c = e.getFirstChild(); c != null; c = c.getNextSibling()) {
            if (c.getNodeType() == Node.ELEMENT_NODE) {
                hatElement = true;
            }
        }
        StringBuilder text = null;
        for (Node c = e.getFirstChild(); c != null; c = c.getNextSibling()) {
            short t = c.getNodeType();
            if (t == Node.TEXT_NODE || t == Node.CDATA_SECTION_NODE) {
                if (text == null) {
                    text = new StringBuilder();
                }
                text.append(c.getNodeValue());
            } else if (t == Node.ELEMENT_NODE) {
                fuegeText(roh, e.getOwnerDocument(), text, hatElement);
                text = null;
                roh.add(c);
            }
        }
        fuegeText(roh, e.getOwnerDocument(), text, hatElement);
        return roh;
    }

    private static void fuegeText(List<Node> roh, Document d, StringBuilder text, boolean hatElement) {
        if (text == null) {
            return;
        }
        String s = text.toString();
        if (hatElement && s.trim().isEmpty()) {
            return;
        }
        roh.add(d.createTextNode(s));
    }

    private static boolean istNs(Attr a) {
        return XMLConstants.XMLNS_ATTRIBUTE_NS_URI.equals(a.getNamespaceURI());
    }

    private static String name(Node n) {
        return n.getLocalName() != null ? n.getLocalName() : n.getNodeName();
    }

    private static String ns(Node n) {
        return n.getNamespaceURI() == null ? "" : n.getNamespaceURI();
    }

    private static String bezeichnung(Node n) {
        return n.getNodeType() == Node.ELEMENT_NODE ? name(n) : "text()";
    }

    private static String kurz(Node n) {
        if (n.getNodeType() == Node.ELEMENT_NODE) {
            return "<" + name(n) + ">";
        }
        String v = n.getNodeValue();
        return "'" + (v.length() > 60 ? v.substring(0, 60) + "..." : v) + "'";
    }

    private static Document parse(String xml) throws Exception {
        DocumentBuilderFactory f = DocumentBuilderFactory.newInstance();
        f.setNamespaceAware(true);
        f.setFeature(XMLConstants.FEATURE_SECURE_PROCESSING, true);
        f.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
        DocumentBuilder b = f.newDocumentBuilder();
        if (xml.length() > 0 && xml.charAt(0) == 0xFEFF) {
            xml = xml.substring(1);
        }
        return b.parse(new InputSource(new StringReader(xml)));
    }
}
