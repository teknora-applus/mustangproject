/*
 * This file is part of Featurepack E-Rechnung VT
 * Copyright by AM - Consulting GmbH 2025
 * License under /AppServer/XML/License-AMC.txt
 */
package org.mustangproject.applus;

import java.io.File;
import java.io.FileWriter;
import java.text.ParseException;
import java.util.Map;

import javax.xml.xpath.XPathExpressionException;

import org.mustangproject.Invoice;
import org.mustangproject.ZUGFeRD.ZUGFeRDInvoiceImporter;
import org.mustangproject.intern.conversion.InboundInvoiceProcessor;
import org.mustangproject.intern.conversion.InternToMustangProcessor;
import org.mustangproject.intern.conversion.MustangToInternProcessor;
import org.mustangproject.intern.conversion.OutboundInvoiceProcessor;
import org.mustangproject.intern.export.ExportFormat;
import org.mustangproject.intern.model.InternInvoice;
import org.mustangproject.intern.worker.InvoiceInputWorker;
import org.mustangproject.intern.worker.XMLInvoiceWorkerImpl;

/**
 * Hauptschnittstelle für die Generierung von E-Rechnungen
 */
public class APplusInterface {
    
    /**
     * Generiert eine E-Rechnung im ZUGFeRD- oder XRechnung-Format
     * 
     * @param rechnungDetails XML-Daten der Eingangsrechnung
     * @param conversionKeys Konvertierungsschlüssel
     * @param tempOutputFile Temporäre Ausgabedatei für Debugging (optional)
     * @return Das generierte E-Rechnungs-XML
     * @throws Exception Bei Verarbeitungsfehlern
     */
    public static String getErechnungXML(String rechnungDetails, Map<String,String> conversionKeys, 
            String tempOutputFile) throws Exception {
        
        // 1. XML-Daten in InternInvoice umwandeln
        // CUSTOM:AMC/MEB:30.11.2026:V3.0 - mit ---MAPPING1 (Datei oder DEFAULT) ueber das pflegbare
        // Mapping, sonst wie bisher fest im Java-Code (V2-Verhalten unveraendert).
        InternInvoice internInvoice;
        if (conversionKeys != null && conversionKeys.containsKey("MAPPING1")) {
            internInvoice = mappeAusgang1(rechnungDetails, conversionKeys);
        } else {
            InvoiceInputWorker xmlWorker = new XMLInvoiceWorkerImpl();
            internInvoice = xmlWorker.processInput(rechnungDetails, conversionKeys);
        }
        
        // Optional: Für Debugging-Zwecke XML ausgeben
        if (tempOutputFile != null) {
            String xmlContent = internInvoice.export(ExportFormat.XML);
            
            // Schreibe XML in temporäre Datei
            File outputFile = new File(tempOutputFile);
            try (FileWriter writer = new FileWriter(outputFile)) {
                writer.write(xmlContent);
            }
        }
        
        // 2. E-Rechnung generieren
        // CUSTOM:AMC/MEB:30.11.2026:V3.0 - mit ---MAPPING2 (Datei oder DEFAULT) ueber das pflegbare
        // Mapping Zwischenformat -> CII, sonst wie bisher fest im Java-Code.
        if (conversionKeys != null && conversionKeys.containsKey("MAPPING2")) {
            return mappeAusgang2(org.mustangproject.intern.format.InternXmlCodec.write(internInvoice), conversionKeys);
        }
        OutboundInvoiceProcessor processor = new InternToMustangProcessor(internInvoice, conversionKeys);
        processor.process();
        
        // 3. XML zurückgeben
        return processor.getInvoiceXML();
    }

    /**
     * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Ausgang Schritt 1 per Mapping: APplus-Rechnungsdaten -> Zwischenformat V3.
     */
    public static String mappeAusgang1Xml(String rechnungDetails, Map<String, String> conversionKeys) throws Exception {
        return new org.mustangproject.intern.format.MappingEngine().transformiere(conversionKeys.get("MAPPING1"),
                org.mustangproject.intern.format.MappingEngine.AUSGANG_1, rechnungDetails, conversionKeys);
    }

    public static InternInvoice mappeAusgang1(String rechnungDetails, Map<String, String> conversionKeys) throws Exception {
        return org.mustangproject.intern.format.InternXmlCodec.read(mappeAusgang1Xml(rechnungDetails, conversionKeys));
    }

    /**
     * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Ausgang Schritt 2 per Mapping: Zwischenformat V3 -> CII.
     * Mapping aus ---MAPPING2 (Datei oder DEFAULT).
     */
    public static String mappeAusgang2(String zwischenformatXml, Map<String, String> conversionKeys) throws Exception {
        return new org.mustangproject.intern.format.MappingEngine().transformiere(conversionKeys.get("MAPPING2"),
                org.mustangproject.intern.format.MappingEngine.AUSGANG_2, zwischenformatXml, conversionKeys);
    }

    /**
     * CUSTOM:AMC/MEB:30.11.2026:V3.0 - Eingang Schritt 1 per Mapping: E-Rechnung (CII/UBL) -> Zwischenformat V3.
     * Mapping aus ---EMAPPING1 (Datei oder DEFAULT).
     */
    public static String mappeEingang1Xml(String eRechnungXml, Map<String, String> conversionKeys) throws Exception {
        return new org.mustangproject.intern.format.MappingEngine().transformiere(conversionKeys.get("EMAPPING1"),
                org.mustangproject.intern.format.MappingEngine.EINGANG_1, eRechnungXml, conversionKeys);
    }

    public static InternInvoice mappeEingang1(String eRechnungXml, Map<String, String> conversionKeys) throws Exception {
        return org.mustangproject.intern.format.InternXmlCodec.read(mappeEingang1Xml(eRechnungXml, conversionKeys));
    }

    public static String generateSimpleInvoice(File file, String outputFormat, String tempOutputFile) throws Exception {
        return generateSimpleInvoice(file, outputFormat, tempOutputFile, null);
    }

    /**
     * CUSTOM:AMC/MEB:30.11.2026:V3.0 - mit ---EMAPPING1 (Datei oder DEFAULT) liest das pflegbare Mapping die
     * E-Rechnung ins Zwischenformat, sonst wie bisher der Mustang-Import (V2-Verhalten unveraendert).
     */
    public static String generateSimpleInvoice(File file, String outputFormat, String tempOutputFile,
            Map<String, String> conversionKeys) throws Exception {
    	//CUSTOM:AMC/MEB:06.11.2026: Rechenabweichung meldet die Validierung, kein Abbruch beim Einlesen
    	ZUGFeRDInvoiceImporter zii = new ZUGFeRDInvoiceImporter();
    	zii.doIgnoreCalculationErrors();
    	zii.setPDFFilename(file.getAbsolutePath());
    	if (conversionKeys != null && conversionKeys.containsKey("EMAPPING1")) {
    		String xml = zii.getMeta();
    		if (xml == null) {
    			throw new Exception("Keine E-Rechnungsdaten (CII/UBL) gefunden: " + file.getName());
    		}
    		return exportiere(mappeEingang1(xml, conversionKeys), outputFormat);
    	}

		Invoice invoice = null;
		invoice = zii.extractInvoice();
		return generateSimpleInvoice(invoice, outputFormat, tempOutputFile);
		
	}
    
	public static String generateSimpleInvoice(Invoice invoice, String outputFormat, String tempOutputFile) throws Exception {
		InboundInvoiceProcessor inboundInvoiceProcessor = InboundInvoiceProcessor.createProcessor(invoice, null);
		inboundInvoiceProcessor.process();
		
		
		return exportiere(inboundInvoiceProcessor.getInternInvoice(), outputFormat);
	}

	private static String exportiere(InternInvoice internInvoice, String outputFormat) throws Exception {
		String simpleInvoice = null;
		ExportFormat format = null;
		switch (outputFormat) {
		case "XML":
			format = ExportFormat.XML;
			break;
		case "JSON":
			format = ExportFormat.JSON;
			break;
		default:
			throw new Exception("Export format " + outputFormat + " is not supported!");
		}
		
		simpleInvoice = internInvoice.export(format);
		
		return simpleInvoice;
	}
}