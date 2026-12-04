/*
 * This file is part of Featurepack E-Rechnung VT
 * Copyright by AM - Consulting GmbH 2025
 * License under /AppServer/XML/License-AMC.txt
 */
package org.mustangproject.intern.format;

import java.io.File;
import java.io.InputStream;
import java.io.StringReader;
import java.io.StringWriter;
import java.net.URL;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import javax.xml.transform.Source;
import javax.xml.transform.stream.StreamSource;

import net.sf.saxon.s9api.Processor;
import net.sf.saxon.s9api.QName;
import net.sf.saxon.s9api.SaxonApiException;
import net.sf.saxon.s9api.Serializer;
import net.sf.saxon.s9api.XdmAtomicValue;
import net.sf.saxon.s9api.XdmValue;
import net.sf.saxon.s9api.XsltCompiler;
import net.sf.saxon.s9api.XsltExecutable;
import net.sf.saxon.s9api.Xslt30Transformer;

/**
 * CUSTOM:AMC/MEB:30.11.2026:V3.0 - fuehrt die pflegbaren Mappings (XSLT 3.0, Saxon) aus.
 *
 * <p>Ein Mapping wird als Datei angegeben oder mit {@code DEFAULT} (bzw. leer) als das im Jar
 * mitgelieferte Standard-Mapping {@code /mapping/<name>.xslt}. Alle Konvertierungsschluessel
 * werden als String-Parameter gleichen Namens uebergeben; das XSLT deklariert nur die, die es braucht.
 * Meldungen aus {@code xsl:message} werden gesammelt ({@link #getMeldungen()}).</p>
 */
public final class MappingEngine {

    /** Standard-Mapping Ausgang Schritt 1: APplus-Rechnungsdaten -> Zwischenformat V3. */
    public static final String AUSGANG_1 = "Anp_ERechnungAusgang_APplusZuIntern";
    /** Standard-Mapping Ausgang Schritt 2: Zwischenformat V3 -> CII (ZUGFeRD/XRechnung). */
    public static final String AUSGANG_2 = "Anp_ERechnungAusgang_InternZuCII";
    /** Standard-Mapping Eingang Schritt 1: CII/UBL -> Zwischenformat V3. */
    public static final String EINGANG_1 = "Anp_ERechnungEingang_EInvoiceZuIntern";

    private static final Processor PROCESSOR = new Processor(false);
    private static final Map<String, XsltExecutable> CACHE = new HashMap<>();

    private final List<String> meldungen = new ArrayList<>();

    /**
     * @param mapping Dateipfad, oder {@code DEFAULT}/leer fuer das mitgelieferte Mapping
     * @param standardName Name des mitgelieferten Mappings (z.B. {@link #AUSGANG_1})
     * @param eingabeXml Eingabedokument
     * @param parameter Konvertierungsschluessel (werden als xsl:param uebergeben)
     */
    public String transformiere(String mapping, String standardName, String eingabeXml, Map<String, String> parameter)
            throws Exception {
        XsltExecutable exe = kompiliere(mapping, standardName);
        Xslt30Transformer t = exe.load30();
        Map<QName, XdmValue> params = new HashMap<>();
        if (parameter != null) {
            for (Map.Entry<String, String> e : parameter.entrySet()) {
                if (e.getKey() != null && e.getKey().matches("[A-Za-z_][A-Za-z0-9_.-]*")) {
                    params.put(new QName(e.getKey()), new XdmAtomicValue(e.getValue() == null ? "" : e.getValue()));
                }
            }
        }
        t.setStylesheetParameters(params);
        t.setMessageHandler(m -> meldungen.add(m.getContent().getStringValue()));
        // Byte-Order-Mark am Anfang (aus Dateien gelesen) vertraegt der Parser im String nicht
        if (eingabeXml != null && !eingabeXml.isEmpty() && eingabeXml.charAt(0) == 0xFEFF) {
            eingabeXml = eingabeXml.substring(1);
        }
        StringWriter w = new StringWriter();
        Serializer s = PROCESSOR.newSerializer(w);
        try {
            t.transform(new StreamSource(new StringReader(eingabeXml)), s);
        } catch (SaxonApiException ex) {
            String grund = meldungen.isEmpty() ? ex.getMessage() : String.join("; ", meldungen);
            throw new Exception("Mapping " + anzeigeName(mapping, standardName) + " fehlgeschlagen: " + grund, ex);
        }
        return w.toString();
    }

    public List<String> getMeldungen() {
        return meldungen;
    }

    /**
     * Prueft nur, ob das Mapping kompiliert (fuer die Pflegeoberflaeche). Liefert null oder die Fehler,
     * je Zeile einer, mit Zeilennummer ("Zeile 12: ...").
     */
    public static String pruefeKompilierung(String mappingDatei) {
        List<String> fehler = new ArrayList<>();
        try {
            compilerMitFehlerliste(fehler).compile(new StreamSource(new File(mappingDatei)));
            return null;
        } catch (SaxonApiException ex) {
            if (fehler.isEmpty()) {
                fehler.add(ex.getMessage());
            }
            return String.join(System.lineSeparator(), fehler);
        }
    }

    /** Compiler, der Uebersetzungsfehler mit Zeilennummer ("Zeile 12: ...") in {@code fehler} sammelt. */
    private static XsltCompiler compilerMitFehlerliste(List<String> fehler) {
        XsltCompiler c = PROCESSOR.newXsltCompiler();
        c.setErrorReporter(e -> {
            if (!e.isWarning()) {
                int zeile = e.getLocation() == null ? -1 : e.getLocation().getLineNumber();
                fehler.add((zeile > 0 ? "Zeile " + zeile + ": " : "") + e.getMessage());
            }
        });
        return c;
    }

    /**
     * Stufe (AUSGANG1, AUSGANG2, EINGANG1) -> Name des Standard-Mappings. Unbekannt = Exception.
     */
    public static String standardName(String stufe) {
        switch (stufe == null ? "" : stufe.trim().toUpperCase()) {
            case "AUSGANG1": return AUSGANG_1;
            case "AUSGANG2": return AUSGANG_2;
            case "EINGANG1": return EINGANG_1;
            default: throw new IllegalArgumentException("Unbekannte Mapping-Stufe: " + stufe
                    + " (erlaubt: AUSGANG1, AUSGANG2, EINGANG1)");
        }
    }

    /** Stufe -> Konvertierungsschluessel, der das Mapping waehlt (MAPPING1, MAPPING2, EMAPPING1). */
    public static String schluessel(String stufe) {
        String n = standardName(stufe);
        return n.equals(AUSGANG_1) ? "MAPPING1" : n.equals(AUSGANG_2) ? "MAPPING2" : "EMAPPING1";
    }

    /** Inhalt des mitgelieferten Standard-Mappings (zum Anlegen einer eigenen Kopie). */
    public static String standardInhalt(String standardName) throws Exception {
        try (InputStream in = MappingEngine.class.getResourceAsStream("/mapping/" + standardName + ".xslt")) {
            if (in == null) {
                throw new IllegalStateException("Standard-Mapping fehlt im Jar: " + standardName);
            }
            return new String(in.readAllBytes(), java.nio.charset.StandardCharsets.UTF_8);
        }
    }

    public static boolean istStandard(String mapping) {
        return mapping == null || mapping.trim().isEmpty() || "DEFAULT".equalsIgnoreCase(mapping.trim());
    }

    private static synchronized XsltExecutable kompiliere(String mapping, String standardName) throws Exception {
        String schluessel;
        Source quelle;
        if (istStandard(mapping)) {
            schluessel = "res:" + standardName;
            URL url = MappingEngine.class.getResource("/mapping/" + standardName + ".xslt");
            if (url == null) {
                throw new IllegalStateException("Standard-Mapping fehlt im Jar: " + standardName);
            }
            quelle = new StreamSource(url.openStream(), url.toExternalForm());
        } else {
            File f = new File(mapping.trim());
            if (!f.isFile()) {
                throw new IllegalArgumentException("Mapping-Datei nicht gefunden: " + f.getAbsolutePath());
            }
            // Datei kann sich aendern (Pflegeoberflaeche) - Zeitstempel im Schluessel
            schluessel = "file:" + f.getAbsolutePath() + "@" + f.lastModified() + ":" + f.length();
            quelle = new StreamSource(f);
        }
        XsltExecutable exe = CACHE.get(schluessel);
        if (exe == null) {
            List<String> fehler = new ArrayList<>();
            try {
                exe = compilerMitFehlerliste(fehler).compile(quelle);
            } catch (SaxonApiException ex) {
                throw new Exception("Mapping " + anzeigeName(mapping, standardName) + " ist fehlerhaft: "
                        + (fehler.isEmpty() ? ex.getMessage() : String.join("; ", fehler)), ex);
            } finally {
                if (quelle instanceof StreamSource && ((StreamSource) quelle).getInputStream() != null) {
                    InputStream in = ((StreamSource) quelle).getInputStream();
                    in.close();
                }
            }
            CACHE.put(schluessel, exe);
        }
        return exe;
    }

    private static String anzeigeName(String mapping, String standardName) {
        return istStandard(mapping) ? standardName + " (Standard)" : mapping;
    }
}
