/*
 * This file is part of Featurepack E-Rechnung VT
 * Copyright by AM - Consulting GmbH 2025
 * License under /AppServer/XML/License-AMC.txt
 */
package org.mustangproject.intern.model;

/**
 * Referenzen einer Position
 */
public class InternItemReferences {
    private String originalInvoice;
    private String originalInvoicePosition;
    private String order;
    private String orderPosition;
    private String deliveryNote;

    // Getter und Setter
    public String getOriginalInvoice() {
        return originalInvoice;
    }

    public void setOriginalInvoice(String originalInvoice) {
        this.originalInvoice = originalInvoice;
    }

    public String getOriginalInvoicePosition() {
        return originalInvoicePosition;
    }

    public void setOriginalInvoicePosition(String originalInvoicePosition) {
        this.originalInvoicePosition = originalInvoicePosition;
    }

    // CUSTOM:AMC/MEB:17.11.2026:V2.8 - Datum der Ursprungs-/Anzahlungsrechnung (BT-26), Span-Feld ANP_URRECHNUNGDATUM
    private java.time.LocalDate originalInvoiceDate;

    public java.time.LocalDate getOriginalInvoiceDate() {
        return originalInvoiceDate;
    }

    public void setOriginalInvoiceDate(java.time.LocalDate originalInvoiceDate) {
        this.originalInvoiceDate = originalInvoiceDate;
    }

    // CUSTOM:AMC/MEB:17.11.2026:V2.8 - PARECHNUNGSART der Ursprungsrechnung (Span-Feld
    // ANP_URPARECHNUNGSART: AN/AB/AV = Anzahlung/Abschlag) und ART der Position
    // (A = Anzahlung) - erkennen die Verrechnung einer Anzahlung/eines Abschlags
    private String originalInvoiceTypePa;
    private String positionType;
    private boolean originalInvoiceTypePaKnown;

    public String getOriginalInvoiceTypePa() {
        return originalInvoiceTypePa;
    }

    public void setOriginalInvoiceTypePa(String originalInvoiceTypePa) {
        this.originalInvoiceTypePa = originalInvoiceTypePa;
    }

    /** true, wenn der Span das Feld ANP_URPARECHNUNGSART liefert (ab V2.8). */
    public boolean isOriginalInvoiceTypePaKnown() {
        return originalInvoiceTypePaKnown;
    }

    public void setOriginalInvoiceTypePaKnown(boolean known) {
        this.originalInvoiceTypePaKnown = known;
    }

    public String getPositionType() {
        return positionType;
    }

    public void setPositionType(String positionType) {
        this.positionType = positionType;
    }

    public String getOrder() {
        return order;
    }

    public void setOrder(String order) {
        this.order = order;
    }

    public String getOrderPosition() {
        return orderPosition;
    }

    public void setOrderPosition(String orderPosition) {
        this.orderPosition = orderPosition;
    }

    public String getDeliveryNote() {
        return deliveryNote;
    }

    public void setDeliveryNote(String deliveryNote) {
        this.deliveryNote = deliveryNote;
    }

    private String customerOrderNumber;
    private String customerOrderPosition;

    public String getCustomerOrderNumber() {
        return customerOrderNumber;
    }

    public void setCustomerOrderNumber(String customerOrderNumber) {
        this.customerOrderNumber = customerOrderNumber;
    }

    public String getCustomerOrderPosition() {
        return customerOrderPosition;
    }

    public void setCustomerOrderPosition(String customerOrderPosition) {
        this.customerOrderPosition = customerOrderPosition;
    }
}