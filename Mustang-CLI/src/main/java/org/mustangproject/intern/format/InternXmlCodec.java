/*
 * This file is part of Featurepack E-Rechnung VT
 * Copyright by AM - Consulting GmbH 2025
 * License under /AppServer/XML/License-AMC.txt
 */
package org.mustangproject.intern.format;

import java.io.StringReader;
import java.io.StringWriter;
import java.lang.reflect.Field;
import java.lang.reflect.Modifier;
import java.lang.reflect.ParameterizedType;
import java.lang.reflect.Type;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

import javax.xml.XMLConstants;
import javax.xml.parsers.DocumentBuilder;
import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.transform.OutputKeys;
import javax.xml.transform.Transformer;
import javax.xml.transform.TransformerFactory;
import javax.xml.transform.dom.DOMSource;
import javax.xml.transform.stream.StreamResult;

import org.mustangproject.intern.model.InternInvoice;
import org.w3c.dom.Document;
import org.w3c.dom.Element;
import org.w3c.dom.Node;
import org.w3c.dom.NodeList;
import org.xml.sax.InputSource;

/**
 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Zwischenformat V3 (XML) fuer das pflegbare Mapping.
 *
 * <p>Vollstaendige, verlustfreie XML-Darstellung von {@link InternInvoice}. Anders als der
 * aeltere {@code XMLInvoiceExporter} (bleibt unveraendert, das Eingangs-XSLT V2 liest ihn)
 * wird hier JEDES Feld des Modells geschrieben und wieder gelesen. Die Elementnamen sind
 * die Java-Feldnamen; die Abbildung laeuft per Reflection, ein neues Modellfeld ist damit
 * automatisch im Format. Unbekannte Feldtypen brechen mit einer Ausnahme ab statt still
 * Daten zu verlieren.</p>
 *
 * <p>Regeln:
 * <ul>
 * <li>Wurzel {@code <invoice version="3">}.</li>
 * <li>{@code null} wird weggelassen; ein fehlendes Element behaelt den Vorgabewert des
 * Konstruktors. Ein Objektfeld, das ausdruecklich {@code null} sein soll (z.B.
 * {@code manualDeliveryAddress} ohne manuelle Lieferadresse), traegt {@code nil="true"}.</li>
 * <li>Ein leeres Element ist der leere String (nicht {@code null}).</li>
 * <li>Zahlen als {@code BigDecimal.toString()} (Skala bleibt erhalten), Datum {@code yyyy-MM-dd},
 * Wahrheitswerte {@code true}/{@code false}.</li>
 * <li>Listen: je Eintrag ein Element {@code <item>}; Maps: {@code <entry key="...">};
 * {@code String[]}: {@code <value>} je Stelle ({@code nil="true"} fuer null).</li>
 * <li>CUSTOM:TEK/MEB:06.12.2026: freie Zusatzdaten gibt es im Kopf ({@code metadata/additionalData}) und je
 * Position ({@code items/item/additionalData/entry[@key]}, Vorgabe null = kein Element), nicht bei
 * Unterpositionen; beide laufen als Map ohne eigenen Code durch diesen Codec.</li>
 * </ul></p>
 */
public final class InternXmlCodec {

    public static final String ROOT = "invoice";
    public static final String VERSION = "3";
    private static final String NIL = "nil";

    private InternXmlCodec() {
    }

    // ------------------------------------------------------------------ schreiben

    public static String write(InternInvoice invoice) throws Exception {
        DocumentBuilderFactory f = DocumentBuilderFactory.newInstance();
        Document doc = f.newDocumentBuilder().newDocument();
        Element root = doc.createElement(ROOT);
        root.setAttribute("version", VERSION);
        doc.appendChild(root);
        writeBean(doc, root, invoice);

        Transformer t = TransformerFactory.newInstance().newTransformer();
        t.setOutputProperty(OutputKeys.INDENT, "yes");
        t.setOutputProperty(OutputKeys.ENCODING, "UTF-8");
        t.setOutputProperty("{http://xml.apache.org/xslt}indent-amount", "2");
        StringWriter w = new StringWriter();
        t.transform(new DOMSource(doc), new StreamResult(w));
        return w.toString();
    }

    private static void writeBean(Document doc, Element parent, Object bean) throws Exception {
        for (Field field : fields(bean.getClass())) {
            Object value = field.get(bean);
            if (value == null) {
                if (isBean(field.getType()) && hasNonNullDefault(bean.getClass(), field)) {
                    Element e = doc.createElement(field.getName());
                    e.setAttribute(NIL, "true");
                    parent.appendChild(e);
                }
                continue;
            }
            Element e = doc.createElement(field.getName());
            writeValue(doc, e, value, field.getGenericType());
            parent.appendChild(e);
        }
    }

    private static void writeValue(Document doc, Element e, Object value, Type type) throws Exception {
        Class<?> raw = rawClass(type);
        if (isScalar(raw)) {
            e.setTextContent(scalarToString(value));
        } else if (raw == String[].class) {
            for (String s : (String[]) value) {
                Element v = doc.createElement("value");
                if (s == null) {
                    v.setAttribute(NIL, "true");
                } else {
                    v.setTextContent(s);
                }
                e.appendChild(v);
            }
        } else if (List.class.isAssignableFrom(raw)) {
            Type elemType = typeArg(type, 0);
            for (Object o : (List<?>) value) {
                Element item = doc.createElement("item");
                if (o == null) {
                    item.setAttribute(NIL, "true");
                } else {
                    writeValue(doc, item, o, elemType);
                }
                e.appendChild(item);
            }
        } else if (Map.class.isAssignableFrom(raw)) {
            // sortiert, damit die Ausgabe unabhaengig von der HashMap-Reihenfolge ist
            Map<?, ?> sorted = new TreeMap<>((Map<?, ?>) value);
            for (Map.Entry<?, ?> en : sorted.entrySet()) {
                Element entry = doc.createElement("entry");
                entry.setAttribute("key", String.valueOf(en.getKey()));
                if (en.getValue() == null) {
                    entry.setAttribute(NIL, "true");
                } else {
                    entry.setTextContent(String.valueOf(en.getValue()));
                }
                e.appendChild(entry);
            }
        } else if (isBean(raw)) {
            writeBean(doc, e, value);
        } else {
            throw new IllegalStateException("Zwischenformat V3: Feldtyp nicht unterstuetzt: " + type);
        }
    }

    // ------------------------------------------------------------------ lesen

    public static InternInvoice read(String xml) throws Exception {
        DocumentBuilderFactory f = DocumentBuilderFactory.newInstance();
        f.setNamespaceAware(false);
        f.setFeature(XMLConstants.FEATURE_SECURE_PROCESSING, true);
        f.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
        DocumentBuilder b = f.newDocumentBuilder();
        Document doc = b.parse(new InputSource(new StringReader(xml)));
        Element root = doc.getDocumentElement();
        if (!ROOT.equals(localName(root))) {
            throw new IllegalArgumentException("Zwischenformat V3: Wurzel <" + ROOT + "> erwartet, gefunden <"
                    + localName(root) + ">");
        }
        InternInvoice invoice = new InternInvoice();
        readBean(root, invoice);
        return invoice;
    }

    private static void readBean(Element parent, Object bean) throws Exception {
        Map<String, Field> byName = new HashMap<>();
        for (Field field : fields(bean.getClass())) {
            byName.put(field.getName(), field);
        }
        for (Element child : children(parent)) {
            Field field = byName.get(localName(child));
            if (field == null) {
                throw new IllegalArgumentException("Zwischenformat V3: unbekanntes Element <" + localName(child)
                        + "> in <" + localName(parent) + ">");
            }
            if (isNil(child)) {
                if (field.getType().isPrimitive()) {
                    throw new IllegalArgumentException("Zwischenformat V3: <" + localName(child)
                            + "> darf nicht nil sein");
                }
                field.set(bean, null);
                continue;
            }
            Object current = field.get(bean);
            field.set(bean, readValue(child, field.getGenericType(), current));
        }
    }

    private static Object readValue(Element e, Type type, Object current) throws Exception {
        Class<?> raw = rawClass(type);
        if (isScalar(raw)) {
            return scalarFromString(e.getTextContent(), raw, localName(e));
        }
        if (raw == String[].class) {
            List<String> values = new ArrayList<>();
            for (Element v : children(e)) {
                values.add(isNil(v) ? null : v.getTextContent());
            }
            return values.toArray(new String[0]);
        }
        if (List.class.isAssignableFrom(raw)) {
            Type elemType = typeArg(type, 0);
            List<Object> list = new ArrayList<>();
            for (Element item : children(e)) {
                list.add(isNil(item) ? null : readValue(item, elemType, newInstanceOrNull(rawClass(elemType))));
            }
            return list;
        }
        if (Map.class.isAssignableFrom(raw)) {
            Map<String, String> map = new HashMap<>();
            for (Element entry : children(e)) {
                map.put(entry.getAttribute("key"), isNil(entry) ? null : entry.getTextContent());
            }
            return map;
        }
        if (isBean(raw)) {
            Object bean = current != null ? current : raw.getDeclaredConstructor().newInstance();
            readBean(e, bean);
            return bean;
        }
        throw new IllegalStateException("Zwischenformat V3: Feldtyp nicht unterstuetzt: " + type);
    }

    // ------------------------------------------------------------------ Hilfen

    /** Alle Instanzfelder (inkl. Oberklassen innerhalb des Modellpakets), zugreifbar gemacht. */
    static List<Field> fields(Class<?> c) {
        List<Field> result = new ArrayList<>();
        for (Class<?> k = c; k != null && isBean(k); k = k.getSuperclass()) {
            List<Field> own = new ArrayList<>();
            for (Field field : k.getDeclaredFields()) {
                int m = field.getModifiers();
                if (Modifier.isStatic(m) || Modifier.isTransient(m) || field.isSynthetic()) {
                    continue;
                }
                field.setAccessible(true);
                own.add(field);
            }
            result.addAll(0, own);
        }
        return result;
    }

    static boolean isBean(Class<?> c) {
        return c.getPackage() != null && "org.mustangproject.intern.model".equals(c.getPackage().getName());
    }

    static boolean isScalar(Class<?> c) {
        return c == String.class || c == BigDecimal.class || c == LocalDate.class
                || c == Boolean.class || c == boolean.class;
    }

    private static String scalarToString(Object value) {
        if (value instanceof BigDecimal) {
            return ((BigDecimal) value).toString();
        }
        if (value instanceof LocalDate) {
            return value.toString(); // ISO yyyy-MM-dd
        }
        return String.valueOf(value);
    }

    private static Object scalarFromString(String text, Class<?> raw, String name) {
        if (raw == String.class) {
            return text;
        }
        String t = text.trim();
        try {
            if (raw == BigDecimal.class) {
                return new BigDecimal(t);
            }
            if (raw == LocalDate.class) {
                return LocalDate.parse(t);
            }
        } catch (RuntimeException ex) {
            throw new IllegalArgumentException("Zwischenformat V3: <" + name + "> ungueltiger Wert '" + text + "'", ex);
        }
        if (raw == Boolean.class || raw == boolean.class) {
            if ("true".equals(t) || "1".equals(t)) {
                return Boolean.TRUE;
            }
            if ("false".equals(t) || "0".equals(t)) {
                return Boolean.FALSE;
            }
            throw new IllegalArgumentException("Zwischenformat V3: <" + name + "> erwartet true/false, gefunden '" + text + "'");
        }
        throw new IllegalStateException("unerreichbar: " + raw);
    }

    private static boolean hasNonNullDefault(Class<?> owner, Field field) {
        try {
            Object fresh = owner.getDeclaredConstructor().newInstance();
            return field.get(fresh) != null;
        } catch (ReflectiveOperationException ex) {
            return true;
        }
    }

    private static Object newInstanceOrNull(Class<?> c) throws ReflectiveOperationException {
        return isBean(c) ? c.getDeclaredConstructor().newInstance() : null;
    }

    private static Class<?> rawClass(Type t) {
        if (t instanceof Class) {
            return (Class<?>) t;
        }
        if (t instanceof ParameterizedType) {
            return (Class<?>) ((ParameterizedType) t).getRawType();
        }
        throw new IllegalStateException("Zwischenformat V3: Typ nicht unterstuetzt: " + t);
    }

    private static Type typeArg(Type t, int i) {
        if (t instanceof ParameterizedType) {
            return ((ParameterizedType) t).getActualTypeArguments()[i];
        }
        throw new IllegalStateException("Zwischenformat V3: Liste ohne Typargument: " + t);
    }

    private static boolean isNil(Element e) {
        return "true".equals(e.getAttribute(NIL));
    }

    private static String localName(Node n) {
        return n.getLocalName() != null ? n.getLocalName() : n.getNodeName();
    }

    private static List<Element> children(Element parent) {
        List<Element> list = new ArrayList<>();
        NodeList nl = parent.getChildNodes();
        for (int i = 0; i < nl.getLength(); i++) {
            if (nl.item(i).getNodeType() == Node.ELEMENT_NODE) {
                list.add((Element) nl.item(i));
            }
        }
        return list;
    }
}
