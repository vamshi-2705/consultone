const express = require("express");
const bcrypt = require("bcryptjs");
const Patient = require("../model/patientModel");
const { createPatientToken, checkValidPatient } = require("../services/patientAuth.js")
const { DoctorModel } = require("../model/doctorModel.js")
const Consultation = require("../model/consultationModel")
const patientIssue = require("../model/patientIssueModel");
const { generateMaskedNumber } = require("../configuration/exotel.js");
const admin = require('../configuration/firebase.js');
const { generateKey, encryptBuffer, decryptBuffer } = require("../services/encryptionService");
const axios = require("axios");
const Notification = require("../model/notificationModel.js");

const multer = require('multer')

const cloudinary = require("../configuration/cloudinary.js")
const streamifier = require("streamifier");// for clodinary
const router = express.Router();
////
// Multer diskStorage---------------
// const storage = multer.diskStorage({
//   destination: function (req, file, cb) {
//     return cb(null,"./uploads/patient")///destination ,patient ka form kaha ja raha hai 
//   },
//   filename: function (req, file, cb) {
//     return cb(null,`${Date.now()}-${file.originalname}`);// name of the file
//   }
// })
// const upload=multer({storage:storage})
//---------------------------------

const storage = multer.memoryStorage(); // stores file in RAM as binary
const upload = multer({
    storage,
    limits: { fileSize: 10 * 1024 * 1024 } // max size 10MB
});

// cloudinary upload pipeline
const uploadToCloudinary = (buffer, folder) => {

    return new Promise((resolve, reject) => {

        const stream = cloudinary.uploader.upload_stream(

            {
                folder: folder,

                resource_type: "raw", // ✅ FIX: allows encrypted / pdf / any binary file

                use_filename: true,

                unique_filename: true

            },

            (error, result) => {

                if (error) {

                    reject(error);

                } else {

                    resolve(result);

                }

            }
        );

        // convert buffer to stream and upload
        streamifier.createReadStream(buffer).pipe(stream);

    });

};

// signup of patient ---------->
router.route("/signup").post(async (req, res) => {
    const { name, email, password, phoneNo } = req.body;

    if (!name || !email || !password || !phoneNo) {
        return res.status(400).json({ error: "fill all the fields" })
    }
    const user = await Patient.findOne({ email });
    if (user) {
        return res.status(400).json({ error: "user already exist" })
    }
    /// password hashing
    const hashedpassword = await bcrypt.hash(password, 10);
    /// new patient create

    const newPatient = await Patient.create({
        name,
        email,
        password: hashedpassword,
        phoneNo,

    })
    const token = createPatientToken(newPatient);
    return res.status(201).json({ token: token });
})
// patient login -------->
router.route("/login").post(async (req, res) => {
    const { email, password } = req.body;
    const patient = await Patient.findOne({ email });
    if (!patient) {
        return res.json({ error: "enter correct email" })
    }
    const match = await bcrypt.compare(password, patient.password);
    if (!match) {
        return res.json({ error: "invalid password" });
    }
    const token = createPatientToken(patient);
    return res.status(200).json({ token: token });

})
// route for the consulation form -------->
//formsubmit by patient---------->
router.route("/form/:doc_id").post(
    checkValidPatient,
    upload.single("patientForm"),
    async (req, res) => {

        try {

            const { full_name, email, age, gender, contactNo, Problem, life_style, type } = req.body;

            const doctor_id = req.params.doc_id;

            if (!doctor_id) {
                return res.json({ error: "doctor id not given" });
            }

            const patient_id = req.patient.id;

            let patientFileUrl = undefined;
            let patientFileKey = undefined;
            let patientFileIv = undefined;

            //------ ENCRYPT + CLOUDINARY UPLOAD ------------//
            if (req.file && req.file.buffer && req.file.buffer.length > 0) {

                // 1. generate secret key
                patientFileKey = generateKey();

                // 2. encrypt file buffer
                const encrypted = encryptBuffer(
                    req.file.buffer,
                    patientFileKey
                );

                patientFileIv = encrypted.iv;

                // 3. upload encrypted file to Cloudinary
                const cloudResult = await uploadToCloudinary(
                    encrypted.encryptedBuffer,
                    "patient_uploads"
                );

                patientFileUrl = cloudResult.secure_url;
            }
            //----------------------------------------------//

            // 4. save consultation with encryption info (only add file fields when present)
            const consultationData = {
                full_name,
                age,
                gender,
                contactNo,
                type,
                Problem,
                life_style,
                patient_id,
                doctor_id,
            };
            if (patientFileUrl != null && patientFileKey != null && patientFileIv != null) {
                consultationData.patientFileUrl = patientFileUrl;
                consultationData.patientFileKey = patientFileKey;
                consultationData.patientFileIv = patientFileIv;
            }

            const con = await Consultation.create(consultationData);

            return res.status(200).json({
                consultation: con
            });

        } catch (error) {

            console.error("Consultation form error:", error);

            res.status(500).json({
                message: "Error creating consultation",
                error: process.env.NODE_ENV !== "production" ? error.message : undefined
            });

        }

    }
);
// route for the user to see unresolved form ----------->
router.route("/unresolved").get(checkValidPatient, async (req, res) => {

    const patient_id = req.patient.id;
    const unResolveDocs = await Consultation.find({ patient_id, status: "pending" }).populate("doctor_id", "name speciality").sort({ createdAt: -1 });
    return res.json({ unResolveDocs });
})
// route for the user to see resolved form-------->
router.route("/resolved").get(checkValidPatient, async (req, res) => {
    const patient_id = req.patient.id;
    const ResolveDocs = await Consultation.find({ patient_id, status: "responded" }).populate("doctor_id", "name speciality").sort({ updatedAt: -1 });
    return res.json({ ResolveDocs })

})
// route to view the form -------->
router.route("/showform/:id").get(
    checkValidPatient,
    async (req, res) => {

        try {

            const consultId = req.params.id;

            const fullform = await Consultation.findById(consultId)
                .populate("doctor_id", "name speciality");

            if (!fullform) {
                return res.status(404).json({
                    message: "Consultation not found"
                });
            }

            let decryptedFileBase64 = null;
            let decryptedFileError = null;

            // decrypt patient file if exists
            if (fullform.patientFileUrl && fullform.patientFileKey && fullform.patientFileIv) {
                try {
                    // download encrypted file (raw bytes from Cloudinary)
                    const response = await axios.get(
                        fullform.patientFileUrl,
                        {
                            responseType: "arraybuffer",
                            maxRedirects: 5
                        }
                    );

                    if (!response.data || (response.data.byteLength !== undefined && response.data.byteLength === 0)) {
                        throw new Error("Downloaded file is empty");
                    }

                    const encryptedData = Buffer.from(response.data);
                    const decryptedBuffer = decryptBuffer(
                        encryptedData,
                        String(fullform.patientFileKey).trim(),
                        String(fullform.patientFileIv).trim()
                    );

                    decryptedFileBase64 = decryptedBuffer.toString("base64");
                } catch (decryptErr) {
                    console.error("Patient file decrypt error:", decryptErr);
                    decryptedFileError = process.env.NODE_ENV !== "production" ? decryptErr.message : "File could not be decrypted";
                }
            }

            return res.json({

                full: fullform,

                decryptedFile: decryptedFileBase64,

                decryptedFileError: decryptedFileError || undefined

            });

        } catch (error) {

            console.log(error);

            res.status(500).json({
                message: "Error fetching consultation"
            });

        }

    }
);
// route for calling a doctor ------------>
router.route("/emergency/masked/:consultId").get(checkValidPatient, async (req, res) => {
    try {
        const consultId = req.params.consultId;
        const patient_id = req.patient.id;

        const consultation = await Consultation.findOne({
            _id: consultId,
            patient_id: patient_id,
            type: "emergency"
        }).populate("doctor_id", "phone");

        if (!consultation) {
            return res.json({
                error: "Emergency case not found for this patient"
            });
        }

        // Get doctor's phone number
        const doctorPhone = consultation.doctor_id?.phone;
        const patientPhone = req.patient?.phoneNo;

        if (!doctorPhone) {
            return res.json({
                error: "Doctor phone number not available",
                maskedNumber: "08045889186" // Fallback
            });
        }

        // Generate masked number using Exotel
        const result = await generateMaskedNumber(
            doctorPhone,
            patientPhone,
            process.env.EXOTEL_VIRTUAL_NUMBER || '08045889186'
        );

        return res.json({
            maskedNumber: result.maskedNumber,
            sessionId: result.sessionId,
            msg: "Use this masked number to call the doctor. Your privacy is protected."
        });
    } catch (error) {
        console.error('Error fetching masked number:', error);
        return res.status(500).json({
            error: "Failed to generate masked number",
            maskedNumber: "08045889186" // Fallback
        });
    }
});
router.route("/profile").get(checkValidPatient, async (req, res) => {
    try {
        const patient_id = req.patient.id;
        const fullPatientInfo = await Patient.findById(patient_id).select("-password -fcmToken");
        if (!fullPatientInfo) {
            return res.status(404).json({ error: "Patient not found" });
        }
        return res.json({ fullPatientInfo });
    } catch (error) {
        console.error('Error fetching patient profile:', error);
        return res.status(500).json({ error: "Failed to fetch profile" });
    }
})
// route to edit the profile --------->
router.route("/edit").post(checkValidPatient, async (req, res) => {
    const patient_id = req.patient.id;
    const { name, email, phoneNo } = req.body;
    const updated = await Patient.findByIdAndUpdate(patient_id, { name, email, phoneNo }, { new: true }).select("-password -fcmToken");
    return res.status(200).json({ patient: updated });
})
// route to get doctors by speciality -------->

// route to get the patient issue
router.route("/problem").post(checkValidPatient, async (req, res) => {
    const { name, registrationID, problem } = req.body;
    const issue = await patientIssue.create({
        name, registrationID, problem,
    })
    return res.json({ issue });
})
router.route("/:speciality").get(checkValidPatient, async (req, res) => {
    try {
        const speciality = req.params.speciality;
        const docs = await DoctorModel.find({ speciality });
        return res.json({ Doclist: docs });
    } catch (e) {
        console.error('Error fetching doctors by speciality:', e);
        return res.status(500).json({ error: 'Server error' });
    }
});

// route to request a video call via FCM ->
router.route("/request-video-call").post(checkValidPatient, async (req, res) => {
    try {
        const { doctorId, consultationId } = req.body;
        const patientName = req.patient.name || "A Patient"; // Using info from token/db

        if (!doctorId || !consultationId) {
            return res.status(400).json({ error: "Doctor ID and Consultation ID are required" });
        }

        const doctor = await DoctorModel.findById(doctorId);
        if (!doctor) {
            return res.status(404).json({ error: "Doctor not found" });
        }

        if (!doctor.fcmToken) {
            return res.status(400).json({ error: "Doctor is currently unavailable for video calls (No active device found)." });
        }

        // Use Jitsi instead of Google Meet to align with existing Patient UI
        const meetLink = `https://meet.jit.si/consultone-${consultationId}`;

        // Prepare FCM Payload
        const message = {
            token: doctor.fcmToken,
            notification: {
                title: "Incoming Video Call 📹",
                body: `${patientName} is requesting a video consultation. Tap to join!`,
            },
            data: {
                type: "video_call",
                meetLink: meetLink,
                callerName: patientName,
                patientId: req.patient.id.toString(),
            },
            android: {
                priority: "high",
                notification: {
                    sound: "default",
                    channelId: "video_call_channel", // Optional high priority channel
                }
            },
            apns: {
                payload: {
                    aps: {
                        sound: 'default'
                    }
                }
            }
        };

        // Send push notification via Firebase Admin
        const response = await admin.messaging().send(message);
        console.log("FCM Video Call request sent successfully:", response);

        return res.status(200).json({
            success: true,
            message: "Notification sent to doctor.",
            meetLink: meetLink
        });

    } catch (error) {
        console.error('Error sending video call request:', error);
        return res.status(500).json({ error: 'Failed to notify doctor for video call' });
    }
});

// route to get all global admin notifications
router.route("/notifications").get(checkValidPatient, async (req, res) => {
    try {
        const notifications = await Notification.find().sort({ createdAt: -1 }).lean();
        return res.status(200).json({ notifications });
    } catch (error) {
        console.error('Error fetching notifications:', error);
        return res.status(500).json({ error: 'Failed to fetch notifications' });
    }
});

module.exports = router;