"""Deliver plain text reports. SES errors must fail the invocation."""


def send_email(ses, sender, recipient, counts, reviews, failures):
    lines = ["Inventory only. No action authorized.", "", "Failed scans", *failures,
             "", "Observed resources by classification"]
    lines.extend(f"{label} = {count}" for label, count in sorted(counts.items()))
    lines.extend(["", "Owner review requested (first 200)", *reviews[:200]])
    subject = "AWS FinOps inventory" + (" INCOMPLETE" if failures else "")
    ses.send_email(
        Source=sender,
        Destination={"ToAddresses": [recipient]},
        Message={"Subject": {"Data": subject}, "Body": {"Text": {"Data": "\n".join(lines)}}},
    )
